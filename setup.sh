#!/bin/bash
set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Script configuration
SCRIPT_NAME="Cloudflare Security Scanner Setup"
MIN_NODE_VERSION=18

echo -e "${BLUE}╔═══════════════════════════════════════════════════════╗${NC}"
echo -e "${BLUE}║  ${SCRIPT_NAME}  ║${NC}"
echo -e "${BLUE}╚═══════════════════════════════════════════════════════╝${NC}"
echo ""

# Function to print status messages
print_status() {
    echo -e "${BLUE}[INFO]${NC} $1"
}

print_success() {
    echo -e "${GREEN}[SUCCESS]${NC} $1"
}

print_warning() {
    echo -e "${YELLOW}[WARNING]${NC} $1"
}

print_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

# Function to check if command exists
command_exists() {
    command -v "$1" >/dev/null 2>&1
}

# Detect OS
detect_os() {
    if [[ "$OSTYPE" == "linux-gnu"* ]]; then
        if [ -f /etc/os-release ]; then
            . /etc/os-release
            OS=$ID
            OS_VERSION=$VERSION_ID
        else
            OS="unknown-linux"
        fi
    elif [[ "$OSTYPE" == "darwin"* ]]; then
        OS="macos"
    else
        OS="unknown"
    fi

    print_status "Detected OS: $OS"
}

# Check Node.js version
check_node() {
    print_status "Checking Node.js installation..."

    if command_exists node; then
        NODE_VERSION=$(node -v | cut -d 'v' -f 2 | cut -d '.' -f 1)
        if [ "$NODE_VERSION" -ge "$MIN_NODE_VERSION" ]; then
            print_success "Node.js $(node -v) is installed (required: v${MIN_NODE_VERSION}+)"
            return 0
        else
            print_warning "Node.js version $(node -v) is too old (required: v${MIN_NODE_VERSION}+)"
            return 1
        fi
    else
        print_warning "Node.js is not installed"
        return 1
    fi
}

# Escape a string for safe use in sed replacement (handles \/, &, and backslashes)
escape_sed_replacement() {
    local s="$1"
    s=${s//\\/\\\\}
    s=${s//&/\\&}
    s=${s//\//\\/}
    printf '%s' "$s"
}

# Install Node.js using nvm (cross-platform)
install_node() {
    print_status "Installing Node.js..."

    if ! command_exists nvm; then
        print_status "Installing nvm (Node Version Manager)..."
        curl -o- https://raw.githubusercontent.com/nvm-sh/nvm/v0.39.0/install.sh | bash

        # Load nvm
        export NVM_DIR="$HOME/.nvm"
        [ -s "$NVM_DIR/nvm.sh" ] && \. "$NVM_DIR/nvm.sh"
    fi

    # Install latest LTS Node.js
    nvm install --lts
    nvm use --lts

    print_success "Node.js installed successfully"
}

# Check and install Docker
check_docker() {
    print_status "Checking Docker installation..."

    if command_exists docker; then
        DOCKER_VERSION=$(docker --version)
        print_success "Docker is installed: $DOCKER_VERSION"
        return 0
    else
        print_warning "Docker is not installed"
        return 1
    fi
}

install_docker() {
    print_status "Installing Docker..."

    case "$OS" in
        ubuntu|debian)
            # Remove old versions
            sudo apt-get remove -y docker docker-engine docker.io containerd runc 2>/dev/null || true

            # Update package index
            sudo apt-get update

            # Install prerequisites
            sudo apt-get install -y \
                ca-certificates \
                curl \
                gnupg \
                lsb-release

            # Add Docker's official GPG key
            sudo mkdir -p /etc/apt/keyrings
            curl -fsSL https://download.docker.com/linux/$OS/gpg | sudo gpg --dearmor -o /etc/apt/keyrings/docker.gpg

            # Set up repository
            echo \
                "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] https://download.docker.com/linux/$OS \
                $(lsb_release -cs) stable" | sudo tee /etc/apt/sources.list.d/docker.list > /dev/null

            # Install Docker Engine
            sudo apt-get update
            sudo apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin

            # Add current user to docker group
            sudo usermod -aG docker $USER

            print_success "Docker installed successfully"
            print_warning "You may need to log out and back in for Docker group permissions to take effect"
            ;;

        fedora|centos|rhel)
            # Remove old versions
            sudo dnf remove -y docker docker-client docker-client-latest docker-common docker-latest \
                docker-latest-logrotate docker-logrotate docker-selinux docker-engine-selinux docker-engine 2>/dev/null || true

            # Install prerequisites
            sudo dnf -y install dnf-plugins-core

            # Add Docker repository
            sudo dnf config-manager --add-repo https://download.docker.com/linux/fedora/docker-ce.repo

            # Install Docker Engine
            sudo dnf install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin

            # Start Docker
            sudo systemctl start docker
            sudo systemctl enable docker

            # Add current user to docker group
            sudo usermod -aG docker $USER

            print_success "Docker installed successfully"
            print_warning "You may need to log out and back in for Docker group permissions to take effect"
            ;;

        macos)
            print_error "Please install Docker Desktop for Mac manually from:"
            print_error "https://www.docker.com/products/docker-desktop"
            exit 1
            ;;

        *)
            print_error "Unsupported OS for automatic Docker installation: $OS"
            print_error "Please install Docker manually from: https://docs.docker.com/engine/install/"
            exit 1
            ;;
    esac
}

# Check and install package manager (pnpm or bun)
check_package_manager() {
    print_status "Checking package manager (pnpm/bun)..."

    if command_exists pnpm; then
        PNPM_VERSION=$(pnpm --version)
        print_success "pnpm is installed: v$PNPM_VERSION"
        PKG_MANAGER="pnpm"
        return 0
    elif command_exists bun; then
        BUN_VERSION=$(bun --version)
        print_success "bun is installed: v$BUN_VERSION"
        PKG_MANAGER="bun"
        return 0
    else
        print_warning "Neither pnpm nor bun is installed"
        return 1
    fi
}

install_package_manager() {
    print_status "Which package manager would you like to install?"
    echo "1) pnpm (recommended)"
    echo "2) bun"
    read -p "Enter choice [1-2]: " choice

    case $choice in
        1)
            print_status "Installing pnpm..."
            npm install -g pnpm
            PKG_MANAGER="pnpm"
            print_success "pnpm installed successfully"
            ;;
        2)
            print_status "Installing bun..."
            curl -fsSL https://bun.sh/install | bash

            # Add bun to PATH for current session
            export BUN_INSTALL="$HOME/.bun"
            export PATH="$BUN_INSTALL/bin:$PATH"

            PKG_MANAGER="bun"
            print_success "bun installed successfully"
            print_warning "You may need to restart your shell or run: source ~/.bashrc (or ~/.zshrc)"
            ;;
        *)
            print_error "Invalid choice. Defaulting to pnpm..."
            npm install -g pnpm
            PKG_MANAGER="pnpm"
            ;;
    esac
}

# Check and install Wrangler
check_wrangler() {
    print_status "Checking Wrangler installation..."

    if command_exists wrangler; then
        WRANGLER_VERSION=$(wrangler --version)
        WRANGLER_INVOKE="wrangler"
        print_success "Wrangler is installed: $WRANGLER_VERSION"
        return 0
    fi

    if [ -x "./node_modules/.bin/wrangler" ]; then
        if ./node_modules/.bin/wrangler --version >/dev/null 2>&1; then
            WRANGLER_VERSION=$(./node_modules/.bin/wrangler --version)
            WRANGLER_INVOKE="./node_modules/.bin/wrangler"
            print_success "Wrangler is installed locally: $WRANGLER_VERSION"
            return 0
        fi
    fi

    if command_exists pnpm; then
        if pnpm dlx -y wrangler --version >/dev/null 2>&1; then
            WRANGLER_VERSION=$(pnpm dlx -y wrangler --version)
            WRANGLER_INVOKE="pnpm dlx wrangler"
            print_success "Wrangler is available via pnpm (dlx): $WRANGLER_VERSION"
            return 0
        fi
    fi

    if command_exists bunx; then
        if bunx --yes wrangler --version >/dev/null 2>&1; then
            WRANGLER_VERSION=$(bunx --yes wrangler --version)
            WRANGLER_INVOKE="bunx wrangler"
            print_success "Wrangler is available via bunx: $WRANGLER_VERSION"
            return 0
        fi
    fi

    print_warning "Wrangler is not installed"
    return 1
}

install_wrangler() {
    print_status "Installing Wrangler (latest)..."
    case "$PKG_MANAGER" in
        pnpm)
            pnpm add wrangler@latest
            WRANGLER_INVOKE="pnpm run wrangler"
            ;;
        bun)
            bun add wrangler@latest
            WRANGLER_INVOKE="bun run wrangler"
            ;;
        *)
            print_warning "Package manager not detected; installing Wrangler globally via npm"
            npm install -g wrangler@latest
            WRANGLER_INVOKE="wrangler"
            ;;
    esac
    print_success "Wrangler installed successfully"
}

# Install project dependencies
install_project_dependencies() {
    print_status "Installing project dependencies with $PKG_MANAGER..."

    if [ -f "package.json" ]; then
        $PKG_MANAGER install
        print_success "Project dependencies installed successfully"
    else
        print_warning "No package.json found in current directory"
        print_warning "Make sure you're running this script from the project root"
    fi
}

# Generate types
generate_types() {
    print_status "Generating TypeScript types from wrangler.jsonc..."

    if [ -f "wrangler.jsonc" ]; then
        $PKG_MANAGER cf-typegen 2>/dev/null || {
            print_warning "Could not generate types automatically. Run '$PKG_MANAGER cf-typegen' manually after setup."
        }
    fi
}

# Generate a secure random token
generate_token() {
    if command_exists openssl; then
        openssl rand -base64 32
    elif command_exists python3; then
        python3 -c "import secrets; print(secrets.token_urlsafe(32))"
    else
        # Fallback to /dev/urandom
        cat /dev/urandom | tr -dc 'a-zA-Z0-9' | fold -w 43 | head -n 1
    fi
}

# Configure scanner settings
configure_scanner() {
    print_status "Configuring security scanner..."

    # Check if wrangler.jsonc already exists
    if [ -f "wrangler.jsonc" ]; then
        print_warning "wrangler.jsonc already exists."
        read -p "Do you want to reconfigure it? (y/n): " reconfigure
        if [[ ! $reconfigure =~ ^[Yy]$ ]]; then
            print_status "Skipping configuration."
            return 0
        fi
        # Extract existing bearer token before overwriting the file
        EXISTING_BEARER_TOKEN=$(grep -o '"SCANNER_BEARER_TOKEN": "[^"]*"' wrangler.jsonc 2>/dev/null | cut -d '"' -f4)
        HAS_EXISTING_TOKEN=0
        if [ -n "$EXISTING_BEARER_TOKEN" ]; then
            HAS_EXISTING_TOKEN=1
        fi
        # Backup existing config
        cp wrangler.jsonc wrangler.jsonc.backup
        print_status "Backed up existing config to wrangler.jsonc.backup"
    fi

    # Copy example config
    if [ ! -f "wrangler.jsonc.example" ]; then
        print_error "wrangler.jsonc.example not found. Make sure you're in the project root."
        return 1
    fi

    cp wrangler.jsonc.example wrangler.jsonc
    print_success "Created wrangler.jsonc from template"

    echo ""
    print_status "Let's configure your security scanner..."
    echo ""

    # Configure authentication
    print_status "${BLUE}Authentication Configuration${NC}"
    echo ""
    read -p "Do you want to enable authentication? (Y/n): " enable_auth
    enable_auth=${enable_auth:-Y}

    if [[ $enable_auth =~ ^[Yy]$ ]]; then
        if [ "${HAS_EXISTING_TOKEN:-0}" -eq 1 ]; then
            echo ""
            print_status "An existing SCANNER_BEARER_TOKEN was found in wrangler.jsonc."
            read -p "Keep existing token? (Y/n): " keep_token
            keep_token=${keep_token:-Y}
            if [[ $keep_token =~ ^[Yy]$ ]]; then
                BEARER_TOKEN="$EXISTING_BEARER_TOKEN"
                echo ""
                echo -e "${GREEN}Using existing Bearer Token:${NC} ${YELLOW}$BEARER_TOKEN${NC}"
                echo ""
            else
                print_status "Generating secure Bearer token..."
                BEARER_TOKEN=$(generate_token)
                echo ""
                echo -e "${GREEN}Generated Bearer Token:${NC} ${YELLOW}$BEARER_TOKEN${NC}"
                echo ""
                print_warning "Save this token securely! You'll need it to authenticate API requests."
                echo ""
                read -p "Press Enter to continue..."
            fi
        else
            # No existing token; generate a new one
            print_status "Generating secure Bearer token..."
            BEARER_TOKEN=$(generate_token)
            echo ""
            echo -e "${GREEN}Generated Bearer Token:${NC} ${YELLOW}$BEARER_TOKEN${NC}"
            echo ""
            print_warning "Save this token securely! You'll need it to authenticate API requests."
            echo ""
            read -p "Press Enter to continue..."
        fi

        # Configure IP whitelist
        echo ""
        print_status "IP Whitelist Configuration"
        echo "Enter comma-separated IP addresses that should bypass token authentication."
        echo "Examples: 192.168.1.100,10.0.0.50 or leave empty for none"
        read -p "Whitelisted IPs: " whitelist_ips

        # Update wrangler.jsonc with generated values
        SAFE_BEARER_TOKEN=$(escape_sed_replacement "$BEARER_TOKEN")
        SAFE_WHITELIST_IPS=$(escape_sed_replacement "$whitelist_ips")
        if [[ "$OSTYPE" == "darwin"* ]]; then
            # macOS sed syntax
            sed -i '' "s/\"SCANNER_BEARER_TOKEN\": \".*\"/\"SCANNER_BEARER_TOKEN\": \"$SAFE_BEARER_TOKEN\"/" wrangler.jsonc
            if [ -n "$whitelist_ips" ]; then
                sed -i '' "s/\"SCANNER_WHITELIST_IPS\": \".*\"/\"SCANNER_WHITELIST_IPS\": \"$SAFE_WHITELIST_IPS\"/" wrangler.jsonc
            fi
        else
            # Linux sed syntax
            sed -i "s/\"SCANNER_BEARER_TOKEN\": \".*\"/\"SCANNER_BEARER_TOKEN\": \"$SAFE_BEARER_TOKEN\"/" wrangler.jsonc
            if [ -n "$whitelist_ips" ]; then
                sed -i "s/\"SCANNER_WHITELIST_IPS\": \".*\"/\"SCANNER_WHITELIST_IPS\": \"$SAFE_WHITELIST_IPS\"/" wrangler.jsonc
            fi
        fi

        print_success "Authentication configured"
    else
        # Disable authentication
        if [[ "$OSTYPE" == "darwin"* ]]; then
            sed -i '' 's/"SCANNER_REQUIRE_AUTH": "true"/"SCANNER_REQUIRE_AUTH": "false"/' wrangler.jsonc
        else
            sed -i 's/"SCANNER_REQUIRE_AUTH": "true"/"SCANNER_REQUIRE_AUTH": "false"/' wrangler.jsonc
        fi
        print_warning "Authentication disabled - scanner will accept all requests!"
    fi

    # Configure domain whitelist
    echo ""
    print_status "${BLUE}Domain Whitelist Configuration${NC}"
    echo "Enter comma-separated domains you're authorized to scan."
    echo "Examples:"
    echo "  - example.com,test.com (exact domains)"
    echo "  - *.example.com (all subdomains)"
    echo "  - Leave empty to allow all domains (NOT recommended)"
    read -p "Allowed domains: " allowed_domains

    if [ -n "$allowed_domains" ]; then
        SAFE_ALLOWED_DOMAINS=$(escape_sed_replacement "$allowed_domains")
        if [[ "$OSTYPE" == "darwin"* ]]; then
            sed -i '' "s/\"ALLOWED_DOMAINS\": \".*\"/\"ALLOWED_DOMAINS\": \"$SAFE_ALLOWED_DOMAINS\"/" wrangler.jsonc
        else
            sed -i "s/\"ALLOWED_DOMAINS\": \".*\"/\"ALLOWED_DOMAINS\": \"$SAFE_ALLOWED_DOMAINS\"/" wrangler.jsonc
        fi
        print_success "Domain whitelist configured: $allowed_domains"
    else
        print_warning "No domain whitelist set - all domains allowed!"
    fi

    # Configure custom domain
    echo ""
    print_status "${BLUE}Custom Domain Configuration${NC}"
    echo "Do you want to configure a custom domain for your scanner?"
    echo "(Otherwise, it will be accessible at <worker-name>.workers.dev)"
    read -p "Configure custom domain? (y/N): " setup_custom_domain
    setup_custom_domain=${setup_custom_domain:-N}

    if [[ $setup_custom_domain =~ ^[Yy]$ ]]; then
        echo ""
        echo "Enter your custom domain (e.g., scanner.yourdomain.com)"
        read -p "Custom domain: " custom_domain

        if [ -n "$custom_domain" ]; then
            # Update the pattern in routes
            SAFE_CUSTOM_DOMAIN=$(escape_sed_replacement "$custom_domain")
            if [[ "$OSTYPE" == "darwin"* ]]; then
                sed -i '' "s/\"pattern\": \"CHANGE-ME\"/\"pattern\": \"$SAFE_CUSTOM_DOMAIN\"/" wrangler.jsonc
            else
                sed -i "s/\"pattern\": \"CHANGE-ME\"/\"pattern\": \"$SAFE_CUSTOM_DOMAIN\"/" wrangler.jsonc
            fi
            print_success "Custom domain configured: $custom_domain"
            echo ""
            print_warning "Remember to:"
            echo "  1. Add a DNS record pointing $custom_domain to your Worker"
            echo "  2. Enable the custom domain in your Cloudflare dashboard"
            echo "  See: https://developers.cloudflare.com/workers/configuration/routing/custom-domains/"
        else
            print_warning "No domain entered - using workers.dev subdomain"
            # Set custom_domain to false
            if [[ "$OSTYPE" == "darwin"* ]]; then
                sed -i '' 's/"custom_domain": true/"custom_domain": false/' wrangler.jsonc
            else
                sed -i 's/"custom_domain": true/"custom_domain": false/' wrangler.jsonc
            fi
        fi
    else
        # User doesn't want custom domain - set to false
        if [[ "$OSTYPE" == "darwin"* ]]; then
            sed -i '' 's/"custom_domain": true/"custom_domain": false/' wrangler.jsonc
        else
            sed -i 's/"custom_domain": true/"custom_domain": false/' wrangler.jsonc
        fi
        print_status "Using default workers.dev subdomain"
    fi

    echo ""
    print_success "Scanner configuration complete!"

    # Save token to a file for reference
    if [[ $enable_auth =~ ^[Yy]$ ]]; then
        echo "$BEARER_TOKEN" > .bearer-token
        chmod 600 .bearer-token
        echo ""
        print_status "Bearer token saved to .bearer-token (for reference)"
        print_warning "Keep this file secure and don't commit it to version control!"
    fi
}

# Setup Wrangler secret for bearer token
setup_wrangler_secret() {
    if [ ! -f ".bearer-token" ]; then
        print_warning "No bearer token found. Skipping secret setup."
        return 0
    fi

    BEARER_TOKEN=$(cat .bearer-token)

    echo ""
    print_status "${BLUE}Wrangler Secret Setup (Recommended for Production)${NC}"
    echo ""
    echo "For production deployments, it's recommended to store the bearer token as a Wrangler secret"
    echo "instead of keeping it in wrangler.jsonc. This keeps the token secure and out of version control."
    echo ""
    read -p "Do you want to set up the bearer token as a Wrangler secret now? (y/N): " setup_secret
    setup_secret=${setup_secret:-N}

    if [[ ! $setup_secret =~ ^[Yy]$ ]]; then
        echo ""
        print_status "Skipping Wrangler secret setup."
        print_warning "You can set it up later with:"
        echo "  echo \"\$(cat .bearer-token)\" | wrangler secret put SCANNER_BEARER_TOKEN"
        return 0
    fi

    # Check if user is logged in to Cloudflare
    echo ""
    print_status "Checking Cloudflare authentication..."

    if ! $WRANGLER_INVOKE whoami >/dev/null 2>&1; then
        print_warning "You're not logged in to Cloudflare."
        echo ""
        read -p "Do you want to login now? (Y/n): " do_login
        do_login=${do_login:-Y}

        if [[ $do_login =~ ^[Yy]$ ]]; then
            print_status "Opening Cloudflare login..."
            $WRANGLER_INVOKE login

            # Check if login was successful
            if ! $WRANGLER_INVOKE whoami >/dev/null 2>&1; then
                print_error "Login failed or was cancelled. Skipping secret setup."
                print_warning "You can set up the secret later with:"
                echo "  echo \"\$(cat .bearer-token)\" | wrangler secret put SCANNER_BEARER_TOKEN"
                return 1
            fi
            print_success "Successfully logged in to Cloudflare!"
        else
            print_status "Skipping login and secret setup."
            print_warning "You can set up the secret later with:"
            echo "  echo \"\$(cat .bearer-token)\" | wrangler secret put SCANNER_BEARER_TOKEN"
            return 0
        fi
    else
        WRANGLER_USER=$($WRANGLER_INVOKE whoami 2>/dev/null | grep "You are logged in" || echo "Logged in")
        print_success "Already logged in to Cloudflare"
    fi

    # Set the secret
    echo ""
    print_status "Setting SCANNER_BEARER_TOKEN as a Wrangler secret..."

    if echo "$BEARER_TOKEN" | $WRANGLER_INVOKE secret put SCANNER_BEARER_TOKEN 2>&1; then
        print_success "Bearer token successfully stored as a Wrangler secret!"

        # Ask if they want to remove it from wrangler.jsonc
        echo ""
        read -p "Remove SCANNER_BEARER_TOKEN from wrangler.jsonc? (recommended) (Y/n): " remove_from_config
        remove_from_config=${remove_from_config:-Y}

        if [[ $remove_from_config =~ ^[Yy]$ ]]; then
            # Comment out the SCANNER_BEARER_TOKEN line
            if [[ "$OSTYPE" == "darwin"* ]]; then
                sed -i '' 's/^\(\s*\)"SCANNER_BEARER_TOKEN":/\1\/\/ "SCANNER_BEARER_TOKEN":/' wrangler.jsonc
            else
                sed -i 's/^\(\s*\)"SCANNER_BEARER_TOKEN":/\1\/\/ "SCANNER_BEARER_TOKEN":/' wrangler.jsonc
            fi
            print_success "Commented out SCANNER_BEARER_TOKEN in wrangler.jsonc"

            # Create .dev.vars for local development
            echo ""
            print_status "Creating .dev.vars for local development..."

            # Check if .dev.vars already exists
            if [ -f ".dev.vars" ]; then
                # Check if SCANNER_BEARER_TOKEN already exists in .dev.vars
                if grep -q "^SCANNER_BEARER_TOKEN=" .dev.vars 2>/dev/null; then
                    # Update existing token
                    if [[ "$OSTYPE" == "darwin"* ]]; then
                        sed -i '' "s/^SCANNER_BEARER_TOKEN=.*/SCANNER_BEARER_TOKEN=$BEARER_TOKEN/" .dev.vars
                    else
                        sed -i "s/^SCANNER_BEARER_TOKEN=.*/SCANNER_BEARER_TOKEN=$BEARER_TOKEN/" .dev.vars
                    fi
                    print_success "Updated SCANNER_BEARER_TOKEN in existing .dev.vars"
                else
                    # Append to existing .dev.vars
                    echo "SCANNER_BEARER_TOKEN=$BEARER_TOKEN" >> .dev.vars
                    print_success "Added SCANNER_BEARER_TOKEN to existing .dev.vars"
                fi
            else
                # Create new .dev.vars
                cat > .dev.vars << EOF
# Local development environment variables
# This file is automatically loaded by 'wrangler dev'
# DO NOT commit this file to version control!

SCANNER_BEARER_TOKEN=$BEARER_TOKEN
EOF
                chmod 600 .dev.vars
                print_success "Created .dev.vars with SCANNER_BEARER_TOKEN"
            fi

            echo ""
            print_status "Configuration summary:"
            echo "  ${GREEN}✓${NC} Production: Token stored as Wrangler secret"
            echo "  ${GREEN}✓${NC} Local dev: Token in .dev.vars (used by 'wrangler dev')"
            echo "  ${GREEN}✓${NC} Reference: Token saved in .bearer-token"
            print_warning "Keep .dev.vars and .bearer-token secure and don't commit them!"
        else
            print_warning "Token remains in wrangler.jsonc and as a secret"
            print_warning "Consider removing it from wrangler.jsonc before committing to version control"
        fi
    else
        print_error "Failed to set Wrangler secret. The token is still in wrangler.jsonc."
        print_warning "You can try again later with:"
        echo "  echo \"\$(cat .bearer-token)\" | wrangler secret put SCANNER_BEARER_TOKEN"
        return 1
    fi
}

# Main installation flow
main() {
    detect_os

    echo ""
    print_status "Starting dependency checks..."
    echo ""

    # Check/Install Node.js
    if ! check_node; then
        read -p "Would you like to install Node.js? (y/n): " install_node_choice
        if [[ $install_node_choice =~ ^[Yy]$ ]]; then
            install_node
        else
            print_error "Node.js is required. Exiting."
            exit 1
        fi
    fi

    echo ""

    # Check/Install Docker
    if ! check_docker; then
        read -p "Would you like to install Docker? (y/n): " install_docker_choice
        if [[ $install_docker_choice =~ ^[Yy]$ ]]; then
            install_docker
        else
            print_warning "Docker is recommended but not strictly required for development"
        fi
    fi

    echo ""

    # Check/Install Package Manager
    if ! check_package_manager; then
        install_package_manager
    fi

    echo ""

    # Check/Install Wrangler
    if ! check_wrangler; then
        read -p "Would you like to install Wrangler using $PKG_MANAGER? (y/n): " install_wrangler_choice
        if [[ $install_wrangler_choice =~ ^[Yy]$ ]]; then
            install_wrangler
        else
            print_error "Wrangler is required for deployment. Exiting."
            exit 1
        fi
    fi

    echo ""

    # Install project dependencies
    read -p "Would you like to install project dependencies now? (y/n): " install_deps_choice
    if [[ $install_deps_choice =~ ^[Yy]$ ]]; then
        install_project_dependencies
    fi

    echo ""

    # Configure scanner
    read -p "Would you like to configure the scanner now? (y/n): " configure_choice
    if [[ $configure_choice =~ ^[Yy]$ ]]; then
        configure_scanner
        # Generate types after configuration
        if [ -f "wrangler.jsonc" ]; then
            generate_types
        fi
        # Setup Wrangler secret (optional)
        setup_wrangler_secret
    else
        print_warning "Remember to configure your scanner before deployment!"
        echo "Run: cp wrangler.jsonc.example wrangler.jsonc"
        echo "Then edit wrangler.jsonc with your settings"
    fi

    echo ""
    echo -e "${GREEN}╔═══════════════════════════════════════════════════════╗${NC}"
    echo -e "${GREEN}║            Setup Complete! 🎉                        ║${NC}"
    echo -e "${GREEN}╚═══════════════════════════════════════════════════════╝${NC}"
    echo ""

    # Show configuration summary if scanner was configured
    if [ -f "wrangler.jsonc" ]; then
        echo -e "${BLUE}Configuration Summary:${NC}"
        if [ -f ".bearer-token" ]; then
            echo -e "  ${GREEN}✓${NC} Bearer Token: $(cat .bearer-token)"

            # Check if token is stored as a secret (commented out in wrangler.jsonc)
            if grep -q '^\s*\/\/ "SCANNER_BEARER_TOKEN":' wrangler.jsonc 2>/dev/null; then
                echo -e "  ${GREEN}✓${NC} Token stored as Wrangler secret (production-ready)"
            else
                echo -e "  ${YELLOW}⚠${NC} Token in wrangler.jsonc (consider using Wrangler secrets for production)"
            fi
        fi
        if grep -q '"SCANNER_REQUIRE_AUTH": "false"' wrangler.jsonc 2>/dev/null; then
            echo -e "  ${YELLOW}⚠${NC} Authentication: DISABLED"
        else
            echo -e "  ${GREEN}✓${NC} Authentication: Enabled"
        fi

        # Show custom domain if configured
        if grep -q '"custom_domain": true' wrangler.jsonc 2>/dev/null; then
            CUSTOM_DOMAIN=$(grep -o '"pattern": "[^"]*"' wrangler.jsonc | cut -d'"' -f4)
            if [ "$CUSTOM_DOMAIN" != "CHANGE-ME" ]; then
                echo -e "  ${GREEN}✓${NC} Custom Domain: $CUSTOM_DOMAIN"
            fi
        else
            echo -e "  ${GREEN}✓${NC} Domain: <worker-name>.workers.dev"
        fi
        echo ""
    fi

    # Check if already logged in
    LOGGED_IN=false
    if $WRANGLER_INVOKE whoami >/dev/null 2>&1; then
        LOGGED_IN=true
    fi

    echo -e "${BLUE}Next Steps:${NC}"
    echo ""

    if [ "$LOGGED_IN" = false ]; then
        echo "1. Login to Cloudflare:"
        echo "   $ $PKG_MANAGER wrangler login"
        echo ""
        echo "2. Start development server:"
        STEP_NUM=3
    else
        echo "1. Start development server:"
        STEP_NUM=2
    fi
    echo "   $ $PKG_MANAGER dev"
    echo ""
    echo "$STEP_NUM. Test your scanner:"
    echo "   # View API documentation"
    echo "   $ open http://localhost:8787/docs"
    echo ""
    if [ -f ".bearer-token" ]; then
        echo "   # Run a scan (with authentication)"
        echo "   $ curl 'http://localhost:8787/enumerate?domain=example.com' \\"
        echo "       -H 'Authorization: Bearer $(cat .bearer-token)'"
    else
        echo "   # Run a scan"
        echo "   $ curl 'http://localhost:8787/enumerate?domain=example.com'"
    fi
    echo ""
    STEP_NUM=$((STEP_NUM + 1))
    echo "$STEP_NUM. Deploy to Cloudflare when ready:"
    echo "   $ $PKG_MANAGER deploy"
    echo ""

    # Show custom domain instructions if configured
    if [ -f "wrangler.jsonc" ] && grep -q '"custom_domain": true' wrangler.jsonc 2>/dev/null; then
        CUSTOM_DOMAIN=$(grep -o '"pattern": "[^"]*"' wrangler.jsonc | cut -d'"' -f4)
        if [ "$CUSTOM_DOMAIN" != "CHANGE-ME" ]; then
            echo "   ${BLUE}Custom Domain Setup:${NC}"
            echo "   After deployment, your scanner will be at: https://$CUSTOM_DOMAIN"
            echo ""
            echo "   Make sure to:"
            echo "   - Configure DNS for $CUSTOM_DOMAIN in Cloudflare"
            echo "   - The custom domain will be automatically provisioned on first deploy"
            echo ""
        fi
    fi

    # Only show secret setup message if token is not already stored as a secret
    if [ -f ".bearer-token" ] && ! grep -q '^\s*\/\/ "SCANNER_BEARER_TOKEN":' wrangler.jsonc 2>/dev/null; then
        echo "   ${YELLOW}For production, consider using Wrangler secrets:${NC}"
        echo "   $ echo \"\$(cat .bearer-token)\" | wrangler secret put SCANNER_BEARER_TOKEN"
        echo ""
    fi

    if [[ $OS == "ubuntu" || $OS == "debian" || $OS == "fedora" || $OS == "centos" || $OS == "rhel" ]]; then
        if groups $USER | grep -q docker; then
            :
        else
            print_warning "Docker group permissions may require logout/login to take effect"
        fi
    fi

    echo -e "${BLUE}Documentation:${NC}"
    echo "  - Main README: README.md"
    echo "  - Scanner API: containers/security-scanner/README.md"
    echo "  - Interactive Docs: http://localhost:8787/docs (after running dev server)"
    echo ""
}

# Run main function
main
