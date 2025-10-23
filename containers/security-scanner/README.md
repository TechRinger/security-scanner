# Security Scanner Container

A containerized security scanning service running on Cloudflare Workers with subdomain enumeration, HTTP probing, and vulnerability scanning capabilities using ProjectDiscovery tools.

This container is the core component of the Cloudflare Security Scanner project, providing a FastAPI-based REST API that wraps industry-standard security tools (subfinder, httpx, nuclei) for edge-native scanning.

## Features

- **Subdomain Enumeration**: Uses `subfinder` to discover subdomains
- **HTTP Probing**: Uses `httpx` with technology detection
- **Vulnerability Scanning**: Uses `nuclei` for comprehensive security testing
- **Security Controls**: API key authentication and domain whitelisting
- **Audit Logging**: All scan requests are logged

## Installed Tools

- subfinder (latest) - Subdomain discovery tool
- httpx (latest) - HTTP probing with tech detection
- nuclei (latest) - Vulnerability scanner with templates

## Configuration

### Environment Variables

Configure the scanner by editing environment variables in the **main project's** `src/container-services.ts` file (located at the repository root):

```typescript
export class SecurityScannerContainer extends Container<Env> {
  envVars = {
    // Set a strong API key for authentication
    SCANNER_API_KEY: "your-secret-api-key-here",

    // Comma-separated list of allowed domains
    // Examples:
    //   "example.com,test.com" - Allow only these domains
    //   "*.example.com" - Allow all subdomains of example.com
    //   "" - Allow all domains (not recommended for production)
    ALLOWED_DOMAINS: "yourdomain.com,*.yournetwork.local",
  };
}
```

**Important**: These environment variables are injected into the container at runtime by the Cloudflare Worker. You do **not** need to set them inside the container or in a `.env` file.

### Container Limits

Adjust container behavior in the main project's `wrangler.jsonc`:

```jsonc
{
  "containers": [
    {
      "class_name": "SecurityScannerContainer",
      "image": "containers/security-scanner",
      "max_instances": 2  // Adjust based on expected load
    }
  ]
}
```

## API Endpoints

### Interactive API Documentation

FastAPI automatically generates interactive API documentation:

- **Swagger UI**: `GET /docs` - Interactive API explorer with request/response testing
- **ReDoc**: `GET /redoc` - Alternative documentation interface with better readability
- **OpenAPI Schema**: `GET /openapi.json` - Raw OpenAPI 3.0 specification

**Access the docs:**
```bash
# During development
http://localhost:8787/docs
http://localhost:8787/redoc

# In production
https://your-worker.workers.dev/docs
https://your-worker.workers.dev/redoc
```

The interactive documentation allows you to:
- Browse all available endpoints
- View request/response schemas
- Test API endpoints directly from the browser
- Download the OpenAPI specification

---

### POST /nuclei/scan

Run nuclei vulnerability scanner on specified hosts with optional parameters.

**Request Body (JSON):**
```json
{
  "hosts": ["https://example.com", "http://test.example.com"],
  "templates": ["cves/", "vulnerabilities/"],
  "severity": ["high", "critical"],
  "tags": ["xss", "sqli"],
  "exclude_tags": ["dos"],
  "rate_limit": 150,
  "concurrency": 25,
  "timeout": 10,
  "retries": 1
}
```

**Parameters:**
- `hosts` (required, array) - List of URLs or IP addresses to scan
- `templates` (optional, array) - Specific template paths or directories to use
- `severity` (optional, array) - Filter by severity: info, low, medium, high, critical
- `tags` (optional, array) - Filter templates by tags (e.g., ["xss", "sqli", "rce"])
- `exclude_tags` (optional, array) - Exclude templates with these tags
- `rate_limit` (optional, number) - Maximum requests per second (1-500, default: 150)
- `concurrency` (optional, number) - Parallel template execution (1-100, default: 25)
- `timeout` (optional, number) - Request timeout in seconds (1-60, default: 10)
- `retries` (optional, number) - Failed request retry attempts (0-5, default: 1)

**Headers:**
- `X-API-Key` (optional, based on configuration) - API key for authentication

**Example Request:**
```bash
curl -X POST "https://your-worker.workers.dev/nuclei/scan" \
  -H "Content-Type: application/json" \
  -H "X-API-Key: your-secret-api-key-here" \
  -d '{
    "hosts": ["https://example.com"],
    "severity": ["high", "critical"],
    "rate_limit": 100
  }'
```

**Example Response:**
```json
{
  "hosts": ["https://example.com"],
  "results": [
    {
      "template": "cves/2021/CVE-2021-12345.yaml",
      "template-id": "CVE-2021-12345",
      "info": {
        "name": "Example Vulnerability",
        "severity": "high",
        "description": "Vulnerability description",
        "tags": ["cve", "xss"]
      },
      "matcher-name": "version-check",
      "type": "http",
      "host": "https://example.com",
      "matched-at": "https://example.com/vulnerable-path",
      "timestamp": "2025-10-20T12:00:00Z"
    }
  ],
  "total_found": 1,
  "command": "nuclei -jsonl -u https://example.com -severity high,critical -rl 100 -silent",
  "scan_duration": "45.23s"
}
```

### GET /enumerate

Enumerate subdomains and probe HTTP endpoints for a domain.

**Query Parameters:**
- `domain` (required) - Domain to scan (e.g., `example.com`)

**Headers:**
- `X-API-Key` (required) - API key for authentication

**Example Request:**
```bash
curl "https://your-worker.workers.dev/enumerate?domain=example.com" \
  -H "X-API-Key: your-secret-api-key-here"
```

**Example Response:**
```json
{
  "domain": "example.com",
  "results": [
    {
      "url": "https://www.example.com",
      "status-code": 200,
      "content-length": 1256,
      "tech": ["Nginx", "Bootstrap"],
      "title": "Example Domain"
    },
    {
      "url": "https://api.example.com",
      "status-code": 200,
      "tech": ["Express", "Node.js"]
    }
  ],
  "total_found": 2,
  "command": "subfinder -d example.com -silent | httpx -json -tech-detect"
}
```

### GET /tools/version

Get information about installed tools and configuration.

**Example Request:**
```bash
curl "https://your-worker.workers.dev/tools/version"
```

**Example Response:**
```json
{
  "subfinder": "v2.6.3",
  "httpx": "v1.3.7",
  "nuclei": "v3.3.8",
  "allowed_domains": ["yourdomain.com", "*.yournetwork.local"],
  "api_key_required": true
}
```

## Security Features

**Note**: As of the latest version, authentication is handled at the **Cloudflare Worker level** (not inside the container). The Worker validates Bearer tokens and IP whitelists before proxying requests to this container.

1. **Worker-Level Authentication** (configured in main `wrangler.jsonc`):
   - Bearer token authentication via `Authorization` header
   - IP whitelist bypass for trusted networks
   - Handled by Hono middleware in `src/app.ts`

2. **Container-Level Security** (configured via environment variables):
   - **Domain Whitelisting**: Only allows scanning of pre-configured domains
   - **Input Validation**: Sanitizes and validates all domain inputs
   - **Timeout Protection**: 5-10 minute timeouts per scan type

3. **Infrastructure Security**:
   - **Rate Limiting**: Container instances limited (configurable in wrangler.jsonc)
   - **Audit Logging**: All requests logged with timestamps and client IPs
   - **Edge Distribution**: Runs on Cloudflare's global network

## Error Responses

**401 Unauthorized** (from Worker - authentication failed):
```json
{
  "error": "Unauthorized",
  "detail": "Missing authorization. Provide Bearer token in Authorization header or ensure your IP is whitelisted."
}
```

**403 Forbidden** (from Container - domain not whitelisted):
```json
{
  "detail": "Domain 'untrusted.com' is not in the allowed domains list."
}
```

**400 Bad Request:**
```json
{
  "detail": "Invalid domain format: not-a-valid-domain"
}
```

**504 Timeout:**
```json
{
  "detail": "Scan timeout exceeded (5 minutes). Try a smaller scope."
}
```

## Usage Notes

- This tool is intended for scanning **your own network** only
- Configure `ALLOWED_DOMAINS` to restrict scanning to your infrastructure
- Set a strong `SCANNER_API_KEY` before deploying to production
- Scan results are not persisted - results are returned immediately
- Large scans may take several minutes to complete

## Commands Executed

### Subdomain Enumeration

The container runs this command for enumerate requests:

```bash
subfinder -d <domain> -silent | httpx -json -tech-detect
```

This pipeline:
1. Uses `subfinder` to enumerate subdomains passively
2. Pipes results to `httpx` for HTTP probing
3. Returns JSON output with technology detection

sample json output:
```json

{
  "domain": "techringer.net",
  "results": [
    {
      "timestamp": "2025-10-20T20:01:08.671245536Z",
      "port": "443",
      "url": "https://gitme.techringer.net",
      "input": "gitme.techringer.net",
      "title": "Gitea: Git with a cup of tea",
      "scheme": "https",
      "content_type": "text/html",
      "method": "GET",
      "host": "192.168.30.78",
      "path": "/",
      "time": "27.982758ms",
      "a": [
        "192.168.30.78"
      ],
      "cname": [
        "gitme.techringer.net"
      ],
      "tech": [
        "Gitea",
        "Go"
      ],
      "words": 1099,
      "lines": 244,
      "status_code": 200,
      "content_length": 13888,
      "failed": false,
      "knowledgebase": {
        "PageType": "nonerror",
        "pHash": 0
      },
      "resolvers": [
        "8.8.8.8:53",
        "1.1.1.1:53"
      ]
    },
  ],
  "total_found": 1,
  "command": "subfinder -d techringer.net -silent | httpx -json -tech-detect"
}
```


### Nuclei Vulnerability Scanning

For nuclei scans, the command is dynamically built based on your request:

```bash
nuclei -jsonl -u <host1> -u <host2> -severity <levels> -tags <tags> -rl <rate> -c <concurrency> -silent
```

Common nuclei options:
- `-u` - Target URL/host
- `-t` - Template path (e.g., `cves/`, `vulnerabilities/`)
- `-severity` - Filter by severity (info, low, medium, high, critical)
- `-tags` - Filter by tags (xss, sqli, rce, etc.)
- `-rl` - Rate limit (requests/second)
- `-c` - Concurrency level
- `-timeout` - Request timeout
- `-retries` - Retry attempts

sample json output:
```json
{
  "hosts": [
    "https://api.techringer.net"
  ],
  "results": [
    {
      "template": "dns/dns-rebinding.yaml",
      "template-url": "https://cloud.projectdiscovery.io/public/dns-rebinding",
      "template-id": "dns-rebinding",
      "template-path": "/root/nuclei-templates/dns/dns-rebinding.yaml",
      "info": {
        "name": "DNS Rebinding Attack",
        "author": [
          "ricardomaia"
        ],
        "tags": [
          "redirect",
          "dns",
          "network"
        ],
        "description": "Detects DNS Rebinding attacks by checking if the DNS response contains a private IPv4 or IPv6 address.\n",
        "reference": [
          "https://capec.mitre.org/data/definitions/275.html",
          "https://payatu.com/blog/dns-rebinding/",
          "https://heimdalsecurity.com/blog/dns-rebinding/"
        ],
        "severity": "unknown",
        "metadata": {
          "max-request": 2
        }
      },
      "extractor-name": "IPv4",
      "type": "dns",
      "host": "api.techringer.net",
      "matched-at": "api.techringer.net",
      "extracted-results": [
        "127.0.0.1"
      ],
      "request": ";; opcode: QUERY, status: NOERROR, id: 22175\n;; flags: rd; QUERY: 1, ANSWER: 0, AUTHORITY: 0, ADDITIONAL: 1\n\n;; OPT PSEUDOSECTION:\n; EDNS: version 0; flags:; udp: 4096\n\n;; QUESTION SECTION:\n;api.techringer.net.\tIN\t A\n",
      "response": ";; opcode: QUERY, status: NOERROR, id: 22175\n;; flags: qr rd ra; QUERY: 1, ANSWER: 1, AUTHORITY: 0, ADDITIONAL: 1\n\n;; OPT PSEUDOSECTION:\n; EDNS: version 0; flags:; udp: 1232\n\n;; QUESTION SECTION:\n;api.techringer.net.\tIN\t A\n\n;; ANSWER SECTION:\napi.techringer.net.\t300\tIN\tA\t127.0.0.1\n",
      "timestamp": "2025-10-20T21:56:44.854794207Z",
      "matcher-status": true
    }
  ],
  "total_found": 1,
  "command": "nuclei -jsonl -u https://api.techringer.net -rl 150 -c 25 -timeout 10 -retries 1 -silent",
  "scan_duration": "10.66s"
}
```

## Development

### Running via Cloudflare Worker (Recommended)

From the **main project root** (not this container directory):

```bash
# Start the Worker with the container
pnpm dev
```

Then access the API at http://localhost:8787:

**Interactive Documentation:**
- Swagger UI: http://localhost:8787/docs
- ReDoc: http://localhost:8787/redoc

**cURL Examples:**
```bash
# Enumerate subdomains
curl "http://localhost:8787/enumerate?domain=yourdomain.com" \
  -H "X-API-Key: your-secret-api-key-here"

# Run nuclei scan
curl -X POST "http://localhost:8787/nuclei/scan" \
  -H "Content-Type: application/json" \
  -H "X-API-Key: your-secret-api-key-here" \
  -d '{"hosts": ["https://yourdomain.com"], "severity": ["high"]}'

# Get tool versions
curl "http://localhost:8787/tools/version"
```

### Testing Container Locally (Advanced)

To test the container independently without the Worker:

```bash
# Build the container image
docker build -t security-scanner .

# Run the container
docker run -p 8082:8082 \
  -e SCANNER_API_KEY="test-key" \
  -e ALLOWED_DOMAINS="example.com" \
  security-scanner

# Test directly
curl "http://localhost:8082/docs"
```

### Modifying the Container

After making changes to the container code:

1. **Edit files** in `containers/security-scanner/app/`
2. **Rebuild** is automatic when running `pnpm dev` (Wrangler rebuilds on changes)
3. **Test** your changes via the Worker at http://localhost:8787

No manual container rebuild is needed during development - Wrangler handles this automatically.
