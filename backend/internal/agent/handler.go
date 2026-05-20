package agent

import (
	"context"
	"encoding/json"
	"errors"
	"log/slog"
	"net/http"
	"sync"
	"time"

	"github.com/kingpinXD/fit-cp/backend/internal/httpio"
)

// heartbeatInterval is how often the streaming response flushes a single
// whitespace byte while the agent loop runs. Keeps mobile TCP sockets warm
// so phones don't drop the long-held HTTP connection. JSON ignores leading
// whitespace so the prefix doesn't corrupt the eventual response body.
const heartbeatInterval = 10 * time.Second

// API holds the dependencies the agent HTTP handler needs. Constructed once
// at startup in main.go and passed into the router.
type API struct {
	Client       LLMClient
	Tools        *Registry
	DefaultModel string
}

// NewAPI wires up an agent handler against a constructed LLM client and tool
// registry. DefaultModel is used when the request body omits "model".
func NewAPI(client LLMClient, tools *Registry, defaultModel string) *API {
	return &API{Client: client, Tools: tools, DefaultModel: defaultModel}
}

type chatRequestBody struct {
	Messages []Message `json:"messages"`
	Model    string    `json:"model"`
	Mode     Mode      `json:"mode,omitempty"`
}

type chatResponseBody struct {
	Messages []Message `json:"messages"`
	Reply    string    `json:"reply"`
}

type chatErrorBody struct {
	Error chatErrorPayload `json:"error"`
}

type chatErrorPayload struct {
	Code    string `json:"code"`
	Message string `json:"message"`
}

// Chat handles POST /v1/agent/chat. The system prompt is added internally so
// callers never include it; including one in the request is rejected.
//
// Validation errors return the usual 4xx + error body. Once validation passes
// we commit to a 200 streaming response: a heartbeat goroutine writes a single
// space byte every 10s to keep the TCP connection warm while the agent loop
// runs, and the final JSON body lands at the end. Agent-side failures after
// that point are reported in the body as {"error": {...}} with status 200.
func (a *API) Chat(w http.ResponseWriter, r *http.Request) {
	if a == nil || a.Client == nil {
		httpio.WriteError(w, "agent_unavailable", http.StatusServiceUnavailable, "agent endpoint is not configured")
		return
	}

	var body chatRequestBody
	if err := json.NewDecoder(r.Body).Decode(&body); err != nil {
		httpio.WriteError(w, "invalid_request", http.StatusBadRequest, "request body must be valid JSON")
		return
	}
	if len(body.Messages) == 0 {
		httpio.WriteError(w, "invalid_request", http.StatusBadRequest, "messages must not be empty")
		return
	}
	for _, m := range body.Messages {
		if m.Role == RoleSystem {
			httpio.WriteError(w, "invalid_request", http.StatusBadRequest, "system messages are added internally; do not include them")
			return
		}
	}
	if !isValidMode(body.Mode) {
		httpio.WriteError(w, "invalid_mode", http.StatusBadRequest, "mode must be \"chat\", \"coach\", or omitted")
		return
	}

	flusher, ok := w.(http.Flusher)
	if !ok {
		httpio.WriteError(w, "agent_error", http.StatusInternalServerError, "response writer does not support streaming")
		return
	}

	model := body.Model
	if model == "" {
		model = a.DefaultModel
	}

	w.Header().Set("Content-Type", "application/json")
	w.WriteHeader(http.StatusOK)
	flusher.Flush()

	resp, runErr := runWithHeartbeat(r.Context(), w, flusher, func(ctx context.Context) (Response, error) {
		return Run(ctx, a.Client, a.Tools, Request{Model: model, Messages: body.Messages, Mode: body.Mode})
	})

	if runErr != nil {
		if errors.Is(runErr, ErrMaxIterations) {
			slog.Warn("agent hit max iterations", "model", model)
			writeStreamingError(w, flusher, "agent_max_iterations", "agent exceeded maximum iterations")
			return
		}
		slog.Error("agent run", "err", runErr)
		writeStreamingError(w, flusher, "agent_error", "agent failed to produce a reply")
		return
	}

	out, err := json.Marshal(chatResponseBody{Messages: resp.Messages, Reply: resp.Reply})
	if err != nil {
		slog.Error("agent response marshal", "err", err)
		writeStreamingError(w, flusher, "agent_error", "failed to encode reply")
		return
	}
	_, _ = w.Write(out)
	flusher.Flush()
}

// runWithHeartbeat invokes fn while a background goroutine flushes a single
// space byte to the response every heartbeatInterval. Writes to w are
// serialised by a mutex because http.ResponseWriter is not safe for concurrent
// use. The heartbeat goroutine stops before fn's result is returned.
func runWithHeartbeat(
	parent context.Context,
	w http.ResponseWriter,
	flusher http.Flusher,
	fn func(context.Context) (Response, error),
) (Response, error) {
	ctx, cancel := context.WithCancel(parent)
	defer cancel()

	var mu sync.Mutex
	done := make(chan struct{})
	go func() {
		defer close(done)
		ticker := time.NewTicker(heartbeatInterval)
		defer ticker.Stop()
		for {
			select {
			case <-ctx.Done():
				return
			case <-ticker.C:
				mu.Lock()
				_, _ = w.Write([]byte(" "))
				flusher.Flush()
				mu.Unlock()
			}
		}
	}()

	resp, err := fn(ctx)
	cancel()
	<-done

	mu.Lock()
	defer mu.Unlock()
	return resp, err
}

func writeStreamingError(w http.ResponseWriter, flusher http.Flusher, code, message string) {
	out, err := json.Marshal(chatErrorBody{Error: chatErrorPayload{Code: code, Message: message}})
	if err != nil {
		return
	}
	_, _ = w.Write(out)
	flusher.Flush()
}
