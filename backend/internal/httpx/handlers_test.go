package httpx_test

import (
	"context"
	"encoding/json"
	"io"
	"net/http"
	"net/http/httptest"
	"testing"

	"github.com/kingpinXD/fit-cp/backend/internal/auth"
	"github.com/kingpinXD/fit-cp/backend/internal/httpx"
	"github.com/kingpinXD/fit-cp/backend/internal/testhelpers"
)

func newTestServer(t *testing.T) *httptest.Server {
	t.Helper()
	pool := testhelpers.RequireDB(t)
	testhelpers.SeedFixtures(t, pool)
	router := httpx.NewRouter(httpx.RouterDeps{
		Pool:   pool,
		AuthMW: auth.DisabledMiddleware(),
	})
	srv := httptest.NewServer(router)
	t.Cleanup(srv.Close)
	return srv
}

func get(t *testing.T, srv *httptest.Server, path string) (int, []byte) {
	t.Helper()
	resp, err := http.Get(srv.URL + path)
	if err != nil {
		t.Fatalf("get %s: %v", path, err)
	}
	defer resp.Body.Close()
	body, _ := io.ReadAll(resp.Body)
	return resp.StatusCode, body
}

func TestHealthz(t *testing.T) {
	srv := newTestServer(t)
	status, body := get(t, srv, "/health")
	if status != http.StatusOK {
		t.Fatalf("status: want 200, got %d", status)
	}
	var got map[string]string
	if err := json.Unmarshal(body, &got); err != nil {
		t.Fatalf("decode: %v: %s", err, body)
	}
	if got["status"] != "ok" || got["db"] != "ok" {
		t.Errorf("unexpected body: %v", got)
	}
}

// The /v1 surface is gated by AuthMW. With a rejecting middleware, /v1/* must
// return 401 regardless of the route inside.
func TestAuthRequiredWhenMiddlewareEnforces(t *testing.T) {
	pool := testhelpers.RequireDB(t)
	testhelpers.SeedFixtures(t, pool)
	rejecting := auth.Middleware(stubVerifier{err: errStub})
	router := httpx.NewRouter(httpx.RouterDeps{Pool: pool, AuthMW: rejecting})
	srv := httptest.NewServer(router)
	defer srv.Close()

	resp, err := http.Get(srv.URL + "/v1/agent/chat")
	if err != nil {
		t.Fatalf("get: %v", err)
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusUnauthorized {
		t.Fatalf("status: want 401, got %d", resp.StatusCode)
	}
}

type stubVerifier struct{ err error }

func (s stubVerifier) VerifyIDToken(_ context.Context, _ string) (string, error) {
	return "", s.err
}

var errStub = errStubError("rejected")

type errStubError string

func (e errStubError) Error() string { return string(e) }
