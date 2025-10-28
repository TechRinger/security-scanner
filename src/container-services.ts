import { Container } from "@cloudflare/containers";

/**
 * Security Scanner Container Configuration
 *
 * This container runs a FastAPI service with ProjectDiscovery tools:
 * - subfinder: Subdomain enumeration
 * - httpx: HTTP probing with technology detection
 * - nuclei: Vulnerability scanning
 *
 * Authentication is handled at the Worker level (see src/app.ts)
 * The container receives domain whitelist configuration from the Worker environment
 */
export class SecurityScannerContainer extends Container<Env> {
  defaultPort = 8082;
  sleepAfter = "5m"; // Hibernate after 5 minutes of inactivity
  override onStart() {
    console.log('Container successfully started');
  }

  override onStop() {
    console.log('Container successfully shut down');
  }

  override onError(error: unknown) {
    console.log('Container error:', error);
  }
  /**
   * Get environment variables to inject into the container
   * ALLOWED_DOMAINS is passed from the Worker's environment configuration
   */
  envVars = {
    // Domain whitelist configuration (passed from Worker env)
    ALLOWED_DOMAINS: this.env.ALLOWED_DOMAINS || "",

    // Note: Authentication is now handled at the Worker level, not in the container
    // The Worker validates Bearer tokens and IP whitelist before proxying to this container
  };
}

