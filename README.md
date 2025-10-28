# Security Scanner (Cloudflare Container Version)

A containerized security scanning service running on Cloudflare Workers with subdomain enumeration, HTTP probing, and vulnerability scanning capabilities powered by ProjectDiscovery tools.

> **⚠️ Note**: This project requires a **Cloudflare Workers Paid plan** ($5/month) or higher to deploy. The Containers API is not available on the free plan.

## Overview

This project provides:
- **Subdomain Enumeration**: Uses `subfinder` for passive subdomain discovery
- **HTTP Probing**: Uses `httpx` with technology detection and detailed response analysis
- **Vulnerability Scanning**: Uses `nuclei` for comprehensive security testing with customizable templates
- **Security Controls**: Bearer token authentication with IP whitelist bypass and domain whitelisting
- **Cloudflare Edge**: Runs on Cloudflare's global network for fast, distributed scanning
- **Container Orchestration**: Leverages Cloudflare Containers and Durable Objects for scalable deployment
- **Automated Setup**: One-command installation script that configures everything for you

## Architecture

The application consists of:

1. **Main Worker** - Hono-based TypeScript application that routes requests to the scanner
2. **Security Scanner Container** - Python FastAPI service with Go-based security tools (subfinder, httpx, nuclei)

## Project Structure

```
├── src/
│   ├── index.ts              # Main worker entry point
│   ├── app.ts                # Hono router
│   └── container-services.ts # Container class definition
├── containers/
│   └── security-scanner/     # Security scanner container
│       ├── Dockerfile        # Python 3.12 + Go 1.24 + security tools
│       ├── requirements.txt  # Python dependencies (FastAPI, uvicorn)
│       ├── app/main.py       # FastAPI security scanner API
│       └── README.md         # Detailed scanner documentation
├── setup.sh                  # Automated installation and configuration script
├── wrangler.jsonc.example    # Configuration template
├── wrangler.jsonc            # Active config (created by setup.sh, gitignored)
├── .dev.vars                 # Local dev secrets (created by setup.sh, gitignored)
├── .bearer-token             # Token reference (created by setup.sh, gitignored)
├── package.json
└── tsconfig.json
```

**Note**: Files like `wrangler.jsonc`, `.dev.vars`, and `.bearer-token` are created by `setup.sh` and are automatically excluded from version control via `.gitignore`.

## Security Scanner Container

- **Port**: 8082
- **Max Instances**: 2 (configurable)
- **Sleep After**: 5 minutes of inactivity (configurable)
- **Base Image**: Python 3.12-alpine with toolchain

### Installed Security Tools

- **subfinder** (latest) - Passive subdomain discovery
- **httpx** (latest) - Fast HTTP probing with technology detection
- **nuclei** (latest) - Vulnerability scanner with template engine

### API Endpoints

- `GET /docs` - Interactive Swagger UI documentation
- `GET /redoc` - ReDoc API documentation
- `GET /openapi.json` - OpenAPI 3.0 specification
- `GET /enumerate?domain=<domain>` - Subdomain enumeration + HTTP probing
- `POST /nuclei/scan` - Vulnerability scanning with customizable parameters
- `GET /tools/version` - Tool versions and configuration info

## Configuration

### Authentication Settings

The scanner supports two authentication methods:

1. **Bearer Token** - Standard token-based authentication
2. **IP Whitelist** - Bypass authentication for trusted IPs

Configure in `wrangler.jsonc`:

```jsonc
{
  "vars": {
    // Authentication configuration
    "SCANNER_REQUIRE_AUTH": "true",  // Set to "false" to disable authentication
    "SCANNER_BEARER_TOKEN": "your-secret-bearer-token-here",  // Change this!
    "SCANNER_WHITELIST_IPS": "192.168.1.100,10.0.0.50",  // Comma-separated trusted IPs

    // Domain whitelist for scanning
    "ALLOWED_DOMAINS": "yourdomain.com,*.yournetwork.local"
  }
}
```

**For production deployment**, use Wrangler secrets for sensitive values:

The `setup.sh` script can configure this automatically during setup. Alternatively, set it manually:

```bash
# Set bearer token as a secret (recommended for production)
echo "your-secure-token-here" | wrangler secret put SCANNER_BEARER_TOKEN
# or use the auto-generated token from setup:
echo "$(cat .bearer-token)" | wrangler secret put SCANNER_BEARER_TOKEN

# Create .dev.vars for local development (automatically loaded by wrangler dev)
echo "SCANNER_BEARER_TOKEN=$(cat .bearer-token)" > .dev.vars

# Whitelist IPs can remain in vars since they're not sensitive
```

### Authentication Methods

#### 1. Bearer Token Authentication

Include the bearer token in the `Authorization` header:

```bash
curl "https://your-worker.workers.dev/enumerate?domain=example.com" \
  -H "Authorization: Bearer your-secret-bearer-token-here"
```

#### 2. IP Whitelist Bypass

Requests from whitelisted IPs automatically bypass token authentication:

- Configure `SCANNER_WHITELIST_IPS` with comma-separated IP addresses
- The Worker checks `cf-connecting-ip` header (Cloudflare's client IP)
- Perfect for internal tools or trusted networks

Example configuration:
```jsonc
"SCANNER_WHITELIST_IPS": "203.0.113.5,192.168.1.0/24,10.0.0.100"
```

### Domain Whitelist

Restrict which domains can be scanned by configuring `ALLOWED_DOMAINS`:

```jsonc
{
  "vars": {
    // Examples:
    "ALLOWED_DOMAINS": "example.com,test.com"  // Exact domains
    // OR
    "ALLOWED_DOMAINS": "*.example.com"  // All subdomains
    // OR
    "ALLOWED_DOMAINS": "example.com,*.mynetwork.local,10.0.0.0/8"  // Mixed
  }
}
```

**Note**: Authentication (Bearer token/IP whitelist) is handled at the Worker level, while domain whitelisting is enforced inside the container.

### Custom Domain (Optional)

Configure a custom domain for your scanner in `wrangler.jsonc`:

```jsonc
{
  "routes": [
    {
      "pattern": "scanner.yourdomain.com",  // Your custom domain
      "custom_domain": true                  // Enable custom domain
    }
  ]
}
```

**To disable custom domain** (use workers.dev subdomain):
```jsonc
{
  "routes": [
    {
      "pattern": "CHANGE-ME",       // Placeholder (not used)
      "custom_domain": false        // Use workers.dev
    }
  ]
}
```

The `setup.sh` script can configure this for you automatically during setup.

### Environment Variables

The container automatically receives Cloudflare environment variables:
- `CLOUDFLARE_LOCATION` - Geographic location
- `CLOUDFLARE_COUNTRY_A2` - Country code
- `CLOUDFLARE_DEPLOYMENT_ID` - Deployment identifier
- `CLOUDFLARE_NODE_ID` - Node identifier
- `CLOUDFLARE_PLACEMENT_ID` - Placement identifier
- `CLOUDFLARE_REGION` - Region information

## Requirements

### Cloudflare Account

**⚠️ IMPORTANT**: This project requires a **Cloudflare Workers Paid plan** or higher to use the Containers API.

- **Free Plan**: ❌ Does not support Containers
- **Workers Paid** ($5/month): ✅ Supports Containers
- **Enterprise Plan**: ✅ Supports Containers with advanced features

[Sign up for Cloudflare Workers](https://dash.cloudflare.com/sign-up/workers-and-pages) | [View pricing details](https://developers.cloudflare.com/workers/platform/pricing/)

### Local Development Dependencies

The automated `setup.sh` script will install these for you, or you can install them manually:

- **Node.js** 18+ (for Workers development)
- **pnpm** or **Bun** (package manager)
- **Wrangler CLI** (Cloudflare Workers CLI)
- **Docker** (for building and testing container images locally)

## Getting Started

### Quick Setup (Recommended)

The automated `setup.sh` script handles everything for you:

**What it does:**
- ✅ Detects and installs missing dependencies (Docker, Node.js, pnpm/Bun, Wrangler)
- ✅ Creates `wrangler.jsonc` from the example template
- ✅ Generates a cryptographically secure Bearer token
- ✅ Guides you through authentication configuration (Bearer token + IP whitelist)
- ✅ Configures domain whitelist for authorized scanning targets
- ✅ Sets up optional custom domain routing
- ✅ **Optionally stores the Bearer token as a Wrangler secret** (production-ready)
- ✅ **Creates `.dev.vars` for local development** when using secrets
- ✅ Logs you into Cloudflare if you choose to set up secrets
- ✅ Installs Node.js project dependencies
- ✅ Generates TypeScript types
- ✅ Saves your Bearer token to `.bearer-token` for reference

**Run the setup:**

```bash
chmod +x setup.sh
./setup.sh
```

The script will interactively prompt you for:
- **Bearer Token** - Auto-generated secure token (saved to `.bearer-token`)
- **IP Whitelist** - Comma-separated IPs that bypass authentication (optional)
- **Domain Whitelist** - Domains you're authorized to scan
- **Custom Domain** - Optional custom domain (e.g., `scanner.yourdomain.com`)
- **Wrangler Secret** - Option to store token as a Cloudflare secret (recommended for production)

After setup completes, you'll have a fully configured `wrangler.jsonc` ready for deployment. If you chose to use Wrangler secrets:
- **Production**: Bearer token stored as a Cloudflare secret (via `wrangler secret put`)
- **Local Development**: Bearer token in `.dev.vars` (automatically loaded by `wrangler dev`)
- **Reference**: Bearer token in `.bearer-token` (for your records)

### Manual Setup (Alternative)

If you prefer to set up manually or the automated script doesn't work for your environment:

**Prerequisites:** Ensure you have Node.js 18+, Docker, and a package manager (pnpm or Bun) installed.

**Steps:**

1. **Clone the repository:**
   ```bash
   git clone <repository-url>
   cd security-scanner
   ```

2. **Install dependencies:**
   ```bash
   pnpm install
   # or
   bun install
   ```

3. **Configure the scanner:**
   ```bash
   # Copy the example configuration
   cp wrangler.jsonc.example wrangler.jsonc

   # Edit wrangler.jsonc and configure:
   # - SCANNER_BEARER_TOKEN (generate a secure token!)
   # - SCANNER_WHITELIST_IPS (your trusted IPs, optional)
   # - ALLOWED_DOMAINS (domains you're authorized to scan)
   ```

4. **Generate TypeScript types:**
   ```bash
   pnpm cf-typegen
   ```

5. **Login to Cloudflare:**
   ```bash
   pnpm wrangler login
   ```

6. **(Optional) Set bearer token as Wrangler secret:**
   ```bash
   # Generate a secure token
   openssl rand -base64 32 > .bearer-token

   # Store as Wrangler secret (recommended for production)
   echo "$(cat .bearer-token)" | wrangler secret put SCANNER_BEARER_TOKEN

   # Create .dev.vars for local development
   echo "SCANNER_BEARER_TOKEN=$(cat .bearer-token)" > .dev.vars
   chmod 600 .dev.vars

   # Comment out SCANNER_BEARER_TOKEN in wrangler.jsonc
   # This ensures the token is only in secrets (production) and .dev.vars (local)
   ```

### Development

**Local Development Environment:**

If you used `setup.sh` to configure Wrangler secrets, your bearer token is stored in two places:
- **`.dev.vars`** - Used by `wrangler dev` for local development (automatically loaded)
- **Wrangler Secrets** - Used by production deployments (stored in Cloudflare)

This separation ensures:
- ✅ Secrets never committed to version control
- ✅ Local development works seamlessly
- ✅ Production deployments use secure secret storage

Start the local development server:
```bash
pnpm dev
# or
pnpm start
```

Access the scanner at:
- **Interactive docs**: http://localhost:8787/docs
- **API docs**: http://localhost:8787/redoc

### Deployment

**Prerequisites:**
- Cloudflare account with **Workers Paid plan** or higher
- Completed setup (run `./setup.sh` or manual configuration)
- Logged in to Cloudflare (`pnpm wrangler login`)

Deploy to Cloudflare Workers:
```bash
pnpm deploy
```

**Default Access:**
- Workers.dev: `https://security-scanner.<your-subdomain>.workers.dev/`

**Custom Domain** (if configured via `setup.sh` or `wrangler.jsonc`):
- Your domain: `https://scanner.yourdomain.com/`
- The custom domain is automatically provisioned on first deployment
- Make sure DNS is configured in Cloudflare for your custom domain

**Production Security:**

The `setup.sh` script can optionally store your bearer token as a Wrangler secret during setup (recommended for production). When you choose this option:
- The token is stored as a Cloudflare secret for production deployments
- A `.dev.vars` file is created for local development
- The token is commented out from `wrangler.jsonc`

If you didn't set it up during installation, you can manually add it:
```bash
# Secure the bearer token as a secret
echo "$(cat .bearer-token)" | wrangler secret put SCANNER_BEARER_TOKEN

# Create .dev.vars for local development
echo "SCANNER_BEARER_TOKEN=$(cat .bearer-token)" > .dev.vars
chmod 600 .dev.vars

# Then comment out or remove SCANNER_BEARER_TOKEN from wrangler.jsonc vars section
```

## Usage Examples

### Subdomain Enumeration

**With Bearer Token:**
```bash
curl "https://your-worker.workers.dev/enumerate?domain=example.com" \
  -H "Authorization: Bearer your-secret-bearer-token-here"
```

**From Whitelisted IP** (no token needed):
```bash
curl "https://your-worker.workers.dev/enumerate?domain=example.com"
```

### Vulnerability Scanning

**With Bearer Token:**
```bash
curl -X POST "https://your-worker.workers.dev/nuclei/scan" \
  -H "Content-Type: application/json" \
  -H "Authorization: Bearer your-secret-bearer-token-here" \
  -d '{
    "hosts": ["https://example.com"],
    "severity": ["high", "critical"],
    "rate_limit": 100
  }'
```

**From Whitelisted IP:**
```bash
curl -X POST "https://your-worker.workers.dev/nuclei/scan" \
  -H "Content-Type: application/json" \
  -d '{
    "hosts": ["https://example.com"],
    "severity": ["high", "critical"]
  }'
```

### Get Tool Information

Public endpoint (no authentication required):
```bash
curl "https://your-worker.workers.dev/scanner/info"
```

## Key Features

- **Edge-Native Security Scanning**: Run security tools on Cloudflare's global network
- **Comprehensive Toolset**: subfinder, httpx, and nuclei integrated in one service
- **Automatic Scaling**: Container instances scale based on demand (up to configured max)
- **Security Controls**: API key authentication, domain whitelisting, input validation
- **Audit Logging**: All scan requests logged with timestamps and details
- **Interactive Documentation**: Auto-generated Swagger UI and ReDoc interfaces
- **Flexible Configuration**: Customizable scan parameters, rate limits, and template selection
- **Fast Response**: Cloudflare Workers cold-start optimization with container hibernation

## Security Features

1. **Dual Authentication**:
   - **Bearer Token** - Industry-standard token authentication (auto-generated by `setup.sh`)
   - **IP Whitelist** - Automatic bypass for trusted networks/IPs
2. **Domain Whitelisting**: Configure `ALLOWED_DOMAINS` to restrict scanning scope (enforced in container)
3. **Edge-Level Security**: Authentication happens at the Worker level before reaching the container
4. **Input Validation**: All inputs sanitized and validated before execution
5. **Rate Limiting**: Container instances limited (configurable in wrangler.jsonc)
6. **Timeout Protection**: Scan timeouts (5-10 minutes) to prevent resource exhaustion
7. **Audit Trail**: Comprehensive logging of all scan requests with client IPs and authentication methods
8. **Secret Management**: `setup.sh` can automatically store tokens as Wrangler secrets (production-ready)

## Important Usage Notes

- **Cloudflare Plan Required**: This project requires a **Workers Paid plan** ($5/month) or higher - the free plan does not support Containers
- **Automated Setup**: Use `./setup.sh` for guided installation with automatic token generation, configuration, and optional Wrangler secret setup
- **Production-Ready Security**: The setup script can automatically store your bearer token as a Wrangler secret (recommended)
- **Authorized Use Only**: This tool is intended for scanning **your own infrastructure** or domains you have explicit permission to test
- **Configure Whitelisting**: Set `ALLOWED_DOMAINS` during setup to restrict scanning to authorized targets
- **Secure Tokens**: The setup script generates cryptographically strong tokens and can store them as Cloudflare secrets
- **No Persistence**: Scan results are returned immediately and not stored
- **Responsible Scanning**: Respect rate limits and avoid overwhelming target systems

## Technologies Used

- **Runtime**: Cloudflare Workers with Containers API
- **API Framework**: Hono (TypeScript)
- **Container API**: FastAPI (Python 3.12)
- **Security Tools**: subfinder, httpx, nuclei (Go)
- **Orchestration**: Cloudflare Durable Objects
- **Build Tool**: Wrangler

## Documentation

For detailed API documentation and scanner usage, see:
- **Container Documentation**: [containers/security-scanner/README.md](containers/security-scanner/README.md)
- **Interactive API Docs**: `/docs` endpoint on deployed worker

## Third-Party Acknowledgments

This project includes unmodified executables from **ProjectDiscovery**  
(https://projectdiscovery.io), including the tools **subfinder**, **httpx**, and **nuclei**,  
licensed under the **MIT License**.

These components are redistributed for compatibility and automation purposes only.  
TechRinger makes no claim of authorship or ownership of these binaries.  
See [`third_party/projectdiscovery/LICENSE`](third_party/projectdiscovery/LICENSE) for full terms.

## License

This project is intended for authorized security testing and educational purposes. Users are responsible for ensuring they have permission to scan target domains and comply with all applicable laws and regulations.
