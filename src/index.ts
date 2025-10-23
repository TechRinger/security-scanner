import { Hono } from "hono";
import { getContainer, getRandom } from "@cloudflare/containers";
import { authMiddleware } from "./middleware";

export const App = new Hono<{ Bindings: Env }>();
export { SecurityScannerContainer } from "@/container-services";


App.get("/", (c) => {
  return c.redirect("https://www.youtube.com/watch?v=xvFZjo5PgG0");
});

App.get("/favicon.ico", (c) => {
  // SVG favicon with security shield icon
  const svg = `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 100">
    <rect width="100" height="100" fill="#1e40af"/>
    <path d="M50 15 L25 25 L25 45 Q25 70 50 85 Q75 70 75 45 L75 25 Z"
          fill="none" stroke="#60a5fa" stroke-width="4"/>
    <path d="M42 50 L47 55 L58 42"
          fill="none" stroke="#60a5fa" stroke-width="4" stroke-linecap="round"/>
  </svg>`;

  return c.body(svg, 200, {
    "Content-Type": "image/svg+xml",
    "Cache-Control": "public, max-age=86400",
  });
});

App.get("/info", authMiddleware, (c) => {
  return c.json({
    service: "Security Scanner",
    version: "1.0.0",
    endpoints: {
      scan: {
        enumerate: "GET /enumerate?domain=<domain>",
        nuclei: "POST /nuclei/scan",
      },
      docs: {
        swagger: "GET /docs",
        redoc: "GET /redoc",
        openapi: "GET /openapi.json",
      },
      info: "GET /scanner/info",
    },
    authentication: {
      required: c.env.SCANNER_REQUIRE_AUTH,
      methods: ["Bearer Token", "IP Whitelist"],
    },
  });
});

// =============================================================================
// Protected Scanner Endpoints (require authentication)
// =============================================================================

/**
 * Enumerate subdomains and probe HTTP endpoints
 * Requires: Bearer token OR whitelisted IP
 */
App.get("/enumerate", authMiddleware, async (c) => {
  const containerService = getContainer(c.env.SECURITY_SCANNER);
  return await containerService.fetch(c.req.raw);
});

/**
 * Run nuclei vulnerability scanner
 * Requires: Bearer token OR whitelisted IP
 */
App.post("/nuclei/scan", authMiddleware, async (c) => {
  const containerService = getContainer(c.env.SECURITY_SCANNER);
  return await containerService.fetch(c.req.raw);
});

// =============================================================================
// Public Information Endpoints (no authentication required)
// =============================================================================

/**
 * Get tool version information and configuration
 * Example of URL rewrite: /scanner/info -> /tools/version
 */
App.get("/scanner/info", authMiddleware,async (c) => {
  const containerService = getContainer(c.env.SECURITY_SCANNER);
  return await containerService.fetch("https://scanner/tools/version");
});

// =============================================================================
// Documentation Endpoints (public - no authentication required)
// =============================================================================

/**
 * FastAPI Swagger UI documentation
 * Public endpoint - no authentication required
 */
App.get("/docs", authMiddleware,async (c) => {
  const containerService = getContainer(c.env.SECURITY_SCANNER);
  return await containerService.fetch(c.req.raw);
});

/**
 * FastAPI ReDoc documentation
 * Public endpoint - no authentication required
 */
App.get("/redoc", authMiddleware, async (c) => {
  const containerService = getContainer(c.env.SECURITY_SCANNER);
  return await containerService.fetch(c.req.raw);
});

/**
 * OpenAPI 3.0 specification
 * Public endpoint - no authentication required
 * Load balances between 2 containers
 */
App.get("/openapi.json", authMiddleware, async (c) => {
  const containerService = await getRandom(c.env.SECURITY_SCANNER);
  return await containerService.fetch(c.req.raw)
});


export default {
  async fetch(
    request: Request,
    env: Env,
    ctx: ExecutionContext,
  ): Promise<Response> {
    return App.fetch(request, env, ctx);
  },
};
