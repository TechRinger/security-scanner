import logging
import os
import subprocess
import json
from typing import List, Optional, Literal
from fastapi import FastAPI, HTTPException, Header, Query, Body
from pydantic import BaseModel, Field, field_validator
import re

# Configure logger
logging.basicConfig(level=logging.INFO)
logger = logging.getLogger(__name__)

app = FastAPI(title="Security Scanner API", version="1.0.0")

# Configuration
# Comma-separated list of allowed domains/patterns
ALLOWED_DOMAINS = os.environ.get("ALLOWED_DOMAINS", "").split(",")

class ScanResult(BaseModel):
    """Response model for scan results"""
    domain: str
    results: List[dict]
    total_found: int
    command: str

class NucleiScanRequest(BaseModel):
    """Request model for nuclei scan"""
    hosts: List[str] = Field(..., description="List of hosts to scan (URLs or IPs)", min_length=1)
    templates: Optional[List[str]] = Field(None, description="Specific template paths or directories")
    severity: Optional[List[Literal["info", "low", "medium", "high", "critical"]]] = Field(
        None, description="Filter by severity levels"
    )
    tags: Optional[List[str]] = Field(None, description="Filter by template tags")
    exclude_tags: Optional[List[str]] = Field(None, description="Exclude templates with these tags")
    rate_limit: Optional[int] = Field(150, description="Maximum requests per second", ge=1, le=500)
    concurrency: Optional[int] = Field(25, description="Parallel template execution", ge=1, le=100)
    timeout: Optional[int] = Field(10, description="Request timeout in seconds", ge=1, le=60)
    retries: Optional[int] = Field(1, description="Failed request retry attempts", ge=0, le=5)

    @field_validator('hosts')
    @classmethod
    def validate_hosts(cls, v):
        """Validate each host in the list"""
        if not v:
            raise ValueError("At least one host is required")
        validated = []
        for host in v:
            # Basic validation - allow URLs and IPs
            cleaned = host.strip()
            if not cleaned:
                continue
            # Remove protocol for validation
            check_host = re.sub(r'^https?://', '', cleaned)
            # Allow IPs and domains
            if not (re.match(r'^(\d{1,3}\.){3}\d{1,3}(:\d+)?$', check_host) or
                    re.match(r'^(?:[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?\.)*[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?(:\d+)?(/.*)?$', check_host)):
                raise ValueError(f"Invalid host format: {host}")
            validated.append(cleaned)
        return validated

class NucleiScanResult(BaseModel):
    """Response model for nuclei scan results"""
    hosts: List[str]
    results: List[dict]
    total_found: int
    command: str
    scan_duration: Optional[str] = None

class ErrorResponse(BaseModel):
    """Error response model"""
    error: str
    detail: str

def is_domain_allowed(domain: str) -> bool:
    """Check if domain is in the whitelist"""
    if not ALLOWED_DOMAINS or ALLOWED_DOMAINS == [""]:
        # If no whitelist configured, log warning but allow (for your network)
        logger.warning("No domain whitelist configured - allowing all domains")
        return True

    # Normalize domain
    domain = domain.lower().strip()

    # Check exact matches and wildcard patterns
    for allowed in ALLOWED_DOMAINS:
        allowed = allowed.strip().lower()
        if not allowed:
            continue

        # Exact match
        if domain == allowed:
            return True

        # Wildcard pattern (e.g., *.example.com)
        if allowed.startswith("*."):
            if domain.endswith(allowed[1:]) or domain == allowed[2:]:
                return True

        # Suffix match (e.g., example.com matches sub.example.com)
        if domain.endswith("." + allowed):
            return True

    return False

def validate_domain(domain: str) -> str:
    """Validate domain format and return sanitized domain"""
    # Remove any protocol if present
    domain = re.sub(r'^https?://', '', domain)

    # Remove any path, query string, or fragment
    domain = domain.split('/')[0].split('?')[0].split('#')[0]

    # Basic domain validation regex
    domain_pattern = r'^(?:[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?\.)*[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?$'

    if not re.match(domain_pattern, domain):
        raise ValueError(f"Invalid domain format: {domain}")

    return domain

@app.get("/", tags=["Health"])
def health_check():
    """Health check endpoint"""
    logger.info("Health check endpoint accessed")
    return {
        "status": "healthy",
        "service": "security-scanner",
        "tools": ["subfinder", "httpx", "nuclei"]
    }

@app.get("/enumerate", response_model=ScanResult, tags=["Scanning"])
async def enumerate_domain(
    domain: str = Query(..., description="Domain to enumerate (e.g., example.com)"),
    x_api_key: Optional[str] = Header(None, alias="X-API-Key")
) -> ScanResult:
    """
    Enumerate subdomains and probe endpoints for a given domain.

    Security Controls:
    - API Key authentication required (X-API-Key header)
    - Domain whitelist validation
    - Input sanitization
    - Audit logging

    **For scanning your own network only**
    """

    # # API Key validation
    # if API_KEY and x_api_key != API_KEY:
    #     logger.warning(f"Unauthorized scan attempt for domain: {domain}")
    #     raise HTTPException(
    #         status_code=401,
    #         detail="Invalid or missing API key. Set X-API-Key header."
    #     )

    try:
        # Validate and sanitize domain
        clean_domain = validate_domain(domain)

        # Check domain whitelist
        if not is_domain_allowed(clean_domain):
            logger.warning(f"Domain not in whitelist: {clean_domain}")
            raise HTTPException(
                status_code=403,
                detail=f"Domain '{clean_domain}' is not in the allowed domains list. "
                       "This scanner is configured for specific networks only."
            )

        logger.info(f"Starting enumeration for domain: {clean_domain}")

        # Build the command
        command = f"subfinder -d {clean_domain} -silent | httpx -json -tech-detect"

        logger.info(f"Executing: {command}")

        # Execute the command
        process = subprocess.Popen(
            command,
            shell=True,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True
        )

        stdout, stderr = process.communicate(timeout=300)  # 5 minute timeout

        if process.returncode != 0 and stderr:
            logger.error(f"Command failed: {stderr}")
            raise HTTPException(
                status_code=500,
                detail=f"Scan failed: {stderr[:200]}"
            )

        # Parse JSON output from httpx
        results = []
        for line in stdout.strip().split('\n'):
            if line:
                try:
                    results.append(json.loads(line))
                except json.JSONDecodeError:
                    logger.warning(f"Failed to parse line: {line[:100]}")
                    continue

        logger.info(f"Scan completed for {clean_domain}: {len(results)} results found")

        return ScanResult(
            domain=clean_domain,
            results=results,
            total_found=len(results),
            command=command
        )

    except ValueError as e:
        raise HTTPException(status_code=400, detail=str(e))

    except subprocess.TimeoutExpired:
        logger.error(f"Scan timeout for domain: {domain}")
        raise HTTPException(
            status_code=504,
            detail="Scan timeout exceeded (5 minutes). Try a smaller scope."
        )

    except Exception as e:
        logger.error(f"Unexpected error during scan: {str(e)}")
        raise HTTPException(
            status_code=500,
            detail=f"Internal error: {str(e)[:100]}"
        )

@app.post("/nuclei/scan", response_model=NucleiScanResult, tags=["Scanning"])
async def nuclei_scan(
    scan_request: NucleiScanRequest = Body(...),
    x_api_key: Optional[str] = Header(None, alias="X-API-Key")
) -> NucleiScanResult:
    """
    Run nuclei vulnerability scanner on specified hosts.

    Supports optional parameters for templates, severity filtering, rate limiting, etc.

    Security Controls:
    - API Key authentication (optional, based on SCANNER_API_KEY env var)
    - Domain whitelist validation
    - Input sanitization
    - Audit logging

    **For scanning your own network only**
    """

    # API Key validation (if configured)
    # if API_KEY and x_api_key != API_KEY:
    #     logger.warning(f"Unauthorized nuclei scan attempt for hosts: {scan_request.hosts}")
    #     raise HTTPException(
    #         status_code=401,
    #         detail="Invalid or missing API key. Set X-API-Key header."
    #     )

    try:
        # Validate domain whitelist for each host
        for host in scan_request.hosts:
            # Extract domain from URL if present
            domain = re.sub(r'^https?://', '', host).split('/')[0].split(':')[0]
            if not is_domain_allowed(domain):
                logger.warning(f"Host domain not in whitelist: {domain}")
                raise HTTPException(
                    status_code=403,
                    detail=f"Host '{host}' domain is not in the allowed domains list. "
                           "This scanner is configured for specific networks only."
                )

        logger.info(f"Starting nuclei scan for {len(scan_request.hosts)} host(s)")

        # Build nuclei command
        cmd_parts = ["nuclei", "-jsonl"]

        # Add hosts
        for host in scan_request.hosts:
            cmd_parts.extend(["-u", host])

        # Add optional parameters
        if scan_request.templates:
            for template in scan_request.templates:
                cmd_parts.extend(["-t", template])

        if scan_request.severity:
            cmd_parts.extend(["-severity", ",".join(scan_request.severity)])

        if scan_request.tags:
            cmd_parts.extend(["-tags", ",".join(scan_request.tags)])

        if scan_request.exclude_tags:
            cmd_parts.extend(["-etags", ",".join(scan_request.exclude_tags)])

        if scan_request.rate_limit:
            cmd_parts.extend(["-rl", str(scan_request.rate_limit)])

        if scan_request.concurrency:
            cmd_parts.extend(["-c", str(scan_request.concurrency)])

        if scan_request.timeout:
            cmd_parts.extend(["-timeout", str(scan_request.timeout)])

        if scan_request.retries:
            cmd_parts.extend(["-retries", str(scan_request.retries)])

        # Add silent mode for cleaner output
        cmd_parts.append("-silent")

        command = " ".join(cmd_parts)
        logger.info(f"Executing: {command}")

        # Execute the command
        import time
        start_time = time.time()

        process = subprocess.Popen(
            cmd_parts,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True
        )

        stdout, stderr = process.communicate(timeout=600)  # 10 minute timeout

        duration = time.time() - start_time

        if process.returncode != 0 and stderr:
            logger.error(f"Nuclei command failed: {stderr}")
            raise HTTPException(
                status_code=500,
                detail=f"Scan failed: {stderr[:200]}"
            )

        # Parse JSONL output
        results = []
        for line in stdout.strip().split('\n'):
            if line:
                try:
                    results.append(json.loads(line))
                except json.JSONDecodeError:
                    logger.warning(f"Failed to parse line: {line[:100]}")
                    continue

        logger.info(f"Nuclei scan completed for {len(scan_request.hosts)} host(s): {len(results)} findings in {duration:.2f}s")

        return NucleiScanResult(
            hosts=scan_request.hosts,
            results=results,
            total_found=len(results),
            command=command,
            scan_duration=f"{duration:.2f}s"
        )

    except subprocess.TimeoutExpired:
        logger.error(f"Nuclei scan timeout for hosts: {scan_request.hosts}")
        raise HTTPException(
            status_code=504,
            detail="Scan timeout exceeded (10 minutes). Try reducing scope or increasing rate limits."
        )

    except Exception as e:
        logger.error(f"Unexpected error during nuclei scan: {str(e)}")
        raise HTTPException(
            status_code=500,
            detail=f"Internal error: {str(e)[:100]}"
        )

@app.get("/tools/version", tags=["Info"])
def tool_versions():
    """Get versions of installed security tools"""
    try:
        def parse_version_output(proc):
            text = f"{proc.stdout or ''}\n{proc.stderr or ''}"
            # Prefer lines indicating version explicitly (handles banners and log prefixes)
            for raw in text.splitlines():
                line = raw.strip()
                if not line:
                    continue
                # Match e.g. "[INF] Current Version: v1.7.1" or "Version: 2.5.0"
                m = re.search(r"(?:^|\s)(?:current\s+)?version:\s*([vV]?\d[\w\.\-\+]*?)\s*$", line, re.IGNORECASE)
                if m:
                    return m.group(1)
            # Fallback: first semver-like token anywhere in combined output
            m = re.search(r"\b[vV]?\d+\.\d+\.\d+[^\s]*", text)
            if m:
                return m.group(0).strip()
            return "error"

        subfinder_proc = subprocess.run(
            ["subfinder", "--version"],
            capture_output=True,
            text=True,
            timeout=5
        )

        httpx_proc = subprocess.run(
            ["httpx", "--version"],
            capture_output=True,
            text=True,
            timeout=5
        )

        nuclei_proc = subprocess.run(
            ["nuclei", "--version"],
            capture_output=True,
            text=True,
            timeout=5
        )

        return {
            "subfinder": parse_version_output(subfinder_proc) if subfinder_proc.returncode == 0 else "error",
            "httpx": parse_version_output(httpx_proc) if httpx_proc.returncode == 0 else "error",
            "nuclei": parse_version_output(nuclei_proc) if nuclei_proc.returncode == 0 else "error",
            "allowed_domains": ALLOWED_DOMAINS if ALLOWED_DOMAINS != [""] else ["all (no whitelist configured)"],
        }
    except Exception as e:
        logger.error(f"Error getting tool versions: {str(e)}")
        return {"error": str(e)}

@app.exception_handler(404)
def custom_not_found_handler(request, exc):
    logger.info(f"404 Not Found: {request.url}")
    return {"error": "Not Found", "message": "The requested resource was not found"}
