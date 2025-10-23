import type { Context, Next } from "hono";


/**
 * Authentication middleware for scanner endpoints
 * - Checks IP whitelist first (bypasses token auth)
 * - Falls back to Bearer token authentication
 */


export async function authMiddleware(c: Context<{ Bindings: Env }>, next: Next) {
  // Get configuration from environment
  const bearerToken = c.env.SCANNER_BEARER_TOKEN;
  const whitelistIPs = c.env.SCANNER_WHITELIST_IPS || "";
  const requireAuth = c.env.SCANNER_REQUIRE_AUTH || "true"; // Default to true

  // If auth is disabled, proceed
  if (!requireAuth) {
    return await next();
  }

  // Get client IP from Cloudflare headers
  const clientIP =
    c.req.header("cf-connecting-ip") ||
    c.req.header("x-forwarded-for")?.split(",")[0].trim() ||
    c.req.header("x-real-ip") ||
    "unknown";

  // Check IP whitelist
  if (whitelistIPs) {
    const allowedIPs = whitelistIPs.split(",").map((ip: string) => ip.trim());

    if (allowedIPs.includes(clientIP)) {
      console.log(`[AUTH] IP whitelist bypass: ${clientIP}`);
      return await next();
    }
  }

  // Check Bearer token
  const authHeader = c.req.header("authorization");

  if (!authHeader) {
    console.warn(`[AUTH] Missing authorization header from ${clientIP}`);
    return c.json(
      {
        error: "Unauthorized",
        detail:
          "Missing authorization. Provide Bearer token in Authorization header or ensure your IP is whitelisted.",
      },
      401,
    );
  }

  const [scheme, token] = authHeader.split(" ");

  if (scheme?.toLowerCase() !== "bearer" || !token) {
    console.warn(`[AUTH] Invalid authorization scheme from ${clientIP}`);
    return c.json(
      {
        error: "Unauthorized",
        detail: "Invalid authorization format. Use: Authorization: Bearer <token>",
      },
      401,
    );
  }

  // Validate token
  if (bearerToken && token !== bearerToken) {
    console.warn(`[AUTH] Invalid token from ${clientIP}`);
    return c.json(
      {
        error: "Unauthorized",
        detail: "Invalid bearer token.",
      },
      401,
    );
  }

  console.log(`[AUTH] Token authentication successful: ${clientIP}`);
  return await next();
}