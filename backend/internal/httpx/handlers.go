package httpx

import (
	"context"
	"log/slog"
	"net/http"
	"time"

	"github.com/jackc/pgx/v5/pgxpool"

	"github.com/kingpinXD/fit-cp/backend/internal/db"
	"github.com/kingpinXD/fit-cp/backend/internal/httpio"
)

// API holds the dependencies handlers need. Constructed once at startup.
type API struct {
	Pool    *pgxpool.Pool
	Queries *db.Queries
}

// NewAPI builds the handler set against a pgx pool.
func NewAPI(pool *pgxpool.Pool) *API {
	return &API{Pool: pool, Queries: db.New(pool)}
}

// Healthz reports server liveness plus a single DB ping result. Public so
// Cloud Run can hit it without an auth token. We avoid /healthz as the path
// because Google Cloud's frontend intercepts that exact lowercase URL before
// it reaches the container.
func (api *API) Healthz(w http.ResponseWriter, r *http.Request) {
	dbStatus := "ok"
	ctx, cancel := context.WithTimeout(r.Context(), 2*time.Second)
	defer cancel()
	if err := api.Pool.Ping(ctx); err != nil {
		dbStatus = "error"
		slog.Warn("db ping failed", "err", err)
	}
	httpio.WriteJSON(w, http.StatusOK, map[string]string{"status": "ok", "db": dbStatus})
}
