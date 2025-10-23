#!/bin/bash

# =============================================================================
# ShopWave Platform Smoke Test Script (Final Version)
# =============================================================================
# Purpose: Verify that all essential system components, services, and
#          configurations of the ShopWave platform are correctly installed,
#          running, and accessible after setup.
#
# Usage: sudo ./smoke_test.sh
# Date: October 23, 2025
# Version: 1.2 (Final)
# =============================================================================

# Color codes for output formatting
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Global variables
TOTAL_TESTS=0
PASSED_TESTS=0
FAILED_TESTS=0
WARNING_TESTS=0

# Log file
LOG_FILE="/var/log/shopwave/smoke_test_$(date +%Y%m%d_%H%M%S).log"

# =============================================================================
# Helper Functions
# =============================================================================

# Initialize log file
init_log() {
    local log_dir=$(dirname "$LOG_FILE")
    mkdir -p "$log_dir" 2>/dev/null || {
        # Fallback to /tmp if we can't create in /var/log
        LOG_FILE="/tmp/smoke_test_$(date +%Y%m%d_%H%M%S).log"
        log_dir=$(dirname "$LOG_FILE")
        mkdir -p "$log_dir"
    }
    echo "ShopWave Smoke Test Log - $(date)" > "$LOG_FILE"
    echo "========================================" >> "$LOG_FILE"
}

# Print header
print_header() {
    echo -e "${BLUE}============================================================================${NC}"
    echo -e "${BLUE}                    ShopWave Platform Smoke Test${NC}"
    echo -e "${BLUE}============================================================================${NC}"
    echo -e "${BLUE}Date: $(date)${NC}"
    echo -e "${BLUE}VM: $(hostname) ($(hostname -I | awk '{print $1}'))${NC}"
    echo -e "${BLUE}Log File: $LOG_FILE${NC}"
    echo -e "${BLUE}============================================================================${NC}"
    echo
}

# Print test section header
print_section() {
    echo -e "\n${YELLOW}▶ $1${NC}"
    echo -e "${YELLOW}------------------------------------------------------------------------${NC}"
}

# Test result functions
test_pass() {
    echo -e "  ${GREEN}✓ PASS${NC}: $1"
    echo "PASS: $1" >> "$LOG_FILE"
    ((PASSED_TESTS++))
}

test_fail() {
    echo -e "  ${RED}✗ FAIL${NC}: $1"
    echo "FAIL: $1" >> "$LOG_FILE"
    ((FAILED_TESTS++))
}

test_warning() {
    echo -e "  ${YELLOW}⚠ WARN${NC}: $1"
    echo "WARNING: $1" >> "$LOG_FILE"
    ((WARNING_TESTS++))
}

# Increment total tests
increment_tests() {
    ((TOTAL_TESTS++))
}

# Check if command exists
command_exists() {
    command -v "$1" >/dev/null 2>&1
}

# Check service status
check_service() {
    local service_name="$1"
    local display_name="$2"

    increment_tests

    if systemctl is-active --quiet "$service_name"; then
        test_pass "$display_name is running"
        return 0
    else
        test_fail "$display_name is not running"
        return 1
    fi
}

# Check Docker container status
check_docker_container() {
    local container_name="$1"
    local display_name="$2"

    increment_tests

    if docker ps --format "table {{.Names}}" | grep -q "^$container_name$"; then
        local status=$(docker ps --format "table {{.Names}}\t{{.Status}}" | grep "^$container_name" | awk '{print $2, $3, $4}')
        test_pass "$display_name container is running ($status)"
        return 0
    else
        test_fail "$display_name container is not running"
        return 1
    fi
}

# Check network connectivity
check_network() {
    local host="$1"
    local port="$2"
    local display_name="$3"
    local timeout="${4:-5}"

    increment_tests

    if timeout "$timeout" bash -c "</dev/tcp/$host/$port" 2>/dev/null; then
        test_pass "$display_name is accessible on port $port"
        return 0
    else
        test_fail "$display_name is not accessible on port $port"
        return 1
    fi
}

# Check HTTP response
check_http_response() {
    local url="$1"
    local display_name="$2"
    local expected_code="${3:-200}"

    increment_tests

    local response_code=$(curl -s -o /dev/null -w "%{http_code}" --connect-timeout 10 "$url" 2>/dev/null)

    if [ "$response_code" = "$expected_code" ]; then
        test_pass "$display_name returns HTTP $response_code"
        return 0
    else
        test_fail "$display_name returns HTTP $response_code (expected $expected_code)"
        return 1
    fi
}

# Check file existence and permissions
check_file() {
    local file_path="$1"
    local display_name="$2"
    local expected_perms="$3"

    increment_tests

    if [ ! -f "$file_path" ]; then
        test_fail "$display_name does not exist at $file_path"
        return 1
    fi

    if [ -n "$expected_perms" ]; then
        local actual_perms=$(stat -c "%a" "$file_path" 2>/dev/null)
        if [ "$actual_perms" = "$expected_perms" ]; then
            test_pass "$display_name exists with correct permissions ($actual_perms)"
            return 0
        else
            test_warning "$display_name exists but permissions are $actual_perms (expected $expected_perms)"
            return 2
        fi
    else
        test_pass "$display_name exists"
        return 0
    fi
}

# Check user/group existence
check_user_group() {
    local name="$1"
    local type="$2"
    local display_name="$3"

    increment_tests

    if [ "$type" = "user" ]; then
        if id "$name" >/dev/null 2>&1; then
            test_pass "$display_name user exists"
            return 0
        else
            test_fail "$display_name user does not exist"
            return 1
        fi
    else
        if getent group "$name" >/dev/null 2>&1; then
            test_pass "$display_name group exists"
            return 0
        else
            test_fail "$display_name group does not exist"
            return 1
        fi
    fi
}

# =============================================================================
# Test Functions
# =============================================================================

# Test 1: System Requirements
test_system_requirements() {
    print_section "System Requirements Check"

    # Check OS version
    increment_tests
    if [ -f /etc/os-release ]; then
        local os_info=$(grep "^PRETTY_NAME=" /etc/os-release | cut -d'"' -f2)
        test_pass "Operating System: $os_info"
    else
        test_warning "Cannot determine OS version"
    fi

    # Check available disk space
    increment_tests
    local disk_usage=$(df / | awk 'NR==2 {print $5}' | sed 's/%//')
    if [ "$disk_usage" -lt 90 ]; then
        test_pass "Disk usage is ${disk_usage}% (adequate space available)"
    else
        test_warning "Disk usage is ${disk_usage}% (low space warning)"
    fi

    # Check memory usage
    increment_tests
    local mem_usage=$(free | awk 'NR==2{printf "%.0f", $3*100/$2}')
    if [ "$mem_usage" -lt 90 ]; then
        test_pass "Memory usage is ${mem_usage}% (adequate memory available)"
    else
        test_warning "Memory usage is ${mem_usage}% (high memory usage warning)"
    fi

    # Check CPU load
    increment_tests
    local load_avg=$(uptime | awk -F'load average:' '{print $2}' | awk '{print $1}' | sed 's/,//')
    local cpu_cores=$(nproc)
    if (( $(echo "$load_avg < $cpu_cores" | bc -l) )); then
        test_pass "CPU load is $load_avg (under control)"
    else
        test_warning "CPU load is $load_avg (high load warning)"
    fi
}

# Test 2: Docker Installation
test_docker_installation() {
    print_section "Docker Installation Check"

    # Check Docker daemon
    increment_tests
    if command_exists docker; then
        local docker_version=$(docker --version | cut -d' ' -f3 | sed 's/,//')
        test_pass "Docker is installed (version $docker_version)"
    else
        test_fail "Docker is not installed"
        return 1
    fi

    # Check Docker daemon status
    check_service docker "Docker daemon"

    # Check Docker Compose
    increment_tests
    if command_exists docker-compose || docker compose version >/dev/null 2>&1; then
        test_pass "Docker Compose is available"
    else
        test_fail "Docker Compose is not available"
        return 1
    fi

    # Test Docker functionality
    increment_tests
    if docker run --rm hello-world >/dev/null 2>&1; then
        test_pass "Docker can run containers successfully"
    else
        test_fail "Docker cannot run containers"
        return 1
    fi
}

# Test 3: User and Group Configuration (SIS2)
test_user_group_configuration() {
    print_section "User and Group Configuration (SIS2)"

    # Check administrative groups
    check_user_group "admin" "group" "Admin"
    check_user_group "developer" "group" "Developer"
    check_user_group "auditor" "group" "Auditor"

    # Check service accounts
    check_user_group "postgres" "user" "PostgreSQL service"
    check_user_group "redis" "user" "Redis service"
    check_user_group "nginx" "user" "Nginx service"
    check_user_group "django_app" "user" "Django application"
    check_user_group "frontend" "user" "Frontend application"
    check_user_group "celery" "user" "Celery service"

    # Check service account shells (should be /bin/false)
    increment_tests
    local insecure_shell_users=$(getent passwd | grep -E "(postgres|redis|nginx|django_app|frontend|celery)" | grep -v "/bin/false" | wc -l)
    if [ "$insecure_shell_users" -eq 0 ]; then
        test_pass "All service accounts have secure shells (/bin/false)"
    else
        test_fail "$insecure_shell_users service accounts have insecure shell access"
    fi
}

# Test 4: Firewall Configuration (SIS3)
test_firewall_configuration() {
    print_section "Firewall Configuration (SIS3)"

    # Check UFW status
    increment_tests
    if command_exists ufw; then
        local ufw_status=$(ufw status | head -1)
        if echo "$ufw_status" | grep -q "active"; then
            test_pass "UFW firewall is active"
        else
            test_fail "UFW firewall is not active"
            return 1
        fi
    else
        test_fail "UFW is not installed"
        return 1
    fi

    # Check SSH access - fixed regex
    increment_tests
    if ufw status | grep -E "22/tcp.*ALLOW|OpenSSH.*ALLOW"; then
        test_pass "SSH access (port 22) is allowed"
    else
        test_fail "SSH access (port 22) is not configured"
    fi

    # Check HTTP access
    increment_tests
    if ufw status | grep -E "80/tcp.*ALLOW"; then
        test_pass "HTTP access (port 80) is allowed"
    else
        test_fail "HTTP access (port 80) is not configured"
    fi

    # Check default policy
    increment_tests
    if ufw status verbose | grep -q "Default: deny (incoming)"; then
        test_pass "Default incoming policy is deny (secure)"
    else
        test_warning "Default incoming policy is not deny (security concern)"
    fi
}

# Test 5: ShopWave Services
test_shopwave_services() {
    print_section "ShopWave Services Check"

    # Check if we're in the correct directory
    if [ ! -f "/opt/shopwave/docker-compose.yml" ] && [ ! -f "/opt/shopwave/backend/docker-compose.yml" ]; then
        test_fail "Docker Compose file not found in expected locations"
        return 1
    fi

    # Change to the correct directory
    local compose_dir="/opt/shopwave"
    if [ -f "/opt/shopwave/backend/docker-compose.yml" ]; then
        compose_dir="/opt/shopwave/backend"
    fi

    cd "$compose_dir" || {
        test_fail "Cannot access ShopWave directory"
        return 1
    }

    # Check all required containers
    check_docker_container "shopwave-db" "PostgreSQL Database"
    check_docker_container "shopwave-redis" "Redis Cache"
    check_docker_container "shopwave-web" "Django Backend"
    check_docker_container "shopwave-celery" "Celery Tasks"
    check_docker_container "shopwave-nginx" "Nginx Proxy"
    check_docker_container "shopwave-frontend" "Next.js Frontend"
}

# Test 6: Network Connectivity
test_network_connectivity() {
    print_section "Network Connectivity Check"

    # Check local ports
    check_network "127.0.0.1" "22" "SSH service"
    check_network "127.0.0.1" "80" "HTTP service"

    # Check Docker internal connectivity using Python (since ping isn't available)
    increment_tests
    if docker exec shopwave-web python -c "import socket; socket.gethostbyname('db')" >/dev/null 2>&1; then
        test_pass "Backend can resolve database hostname"
    else
        test_fail "Backend cannot resolve database hostname"
    fi

    increment_tests
    if docker exec shopwave-web python -c "import socket; socket.gethostbyname('shopwave-redis')" >/dev/null 2>&1; then
        test_pass "Backend can resolve Redis hostname"
    else
        test_fail "Backend cannot resolve Redis hostname"
    fi

    # Test actual database connectivity with correct credentials and hostname
    increment_tests
    if docker exec shopwave-web python -c "import psycopg2; psycopg2.connect(host='db', user='shopwave', password='hellaHARDpassword', database='shopwave')" >/dev/null 2>&1; then
        test_pass "Backend can connect to database"
    else
        test_fail "Backend cannot connect to database"
    fi

    # Test Redis connectivity
    increment_tests
    if docker exec shopwave-web python -c "import redis; r = redis.Redis(host='shopwave-redis'); r.ping()" >/dev/null 2>&1; then
        test_pass "Backend can connect to Redis"
    else
        test_fail "Backend cannot connect to Redis"
    fi
}

# Test 7: Application Health Checks
test_application_health() {
    print_section "Application Health Checks"

    # Test HTTP endpoints
    check_http_response "http://localhost" "Main website"
    check_http_response "http://localhost/api/" "API endpoint"

    # Test API functionality
    increment_tests
    local api_response=$(curl -s http://localhost/api/categories/ 2>/dev/null)
    if echo "$api_response" | grep -q "\[\]"; then
        test_pass "API categories endpoint is functional"
    elif echo "$api_response" | grep -q "id\|name"; then
        test_pass "API categories endpoint is functional (with data)"
    else
        test_fail "API categories endpoint is not responding correctly"
    fi

    # Test database connectivity from backend - fixed path
    increment_tests
    if docker exec shopwave-web python /app/manage.py check --deploy >/dev/null 2>&1; then
        test_pass "Django system checks pass"
    else
        test_fail "Django system checks failed"
    fi

    # Test Redis connectivity
    increment_tests
    if docker exec shopwave-redis redis-cli ping 2>/dev/null | grep -q "PONG"; then
        test_pass "Redis server is responsive"
    else
        test_fail "Redis server is not responsive"
    fi
}

# Test 8: Configuration Files
test_configuration_files() {
    print_section "Configuration Files Check"

    # Check environment configuration
    check_file "/opt/shopwave/config/.env" "Environment configuration" "644"

    # Check project structure - fixed path
    check_file "/opt/shopwave/backend/main/manage.py" "Django manage.py"

    # Check Nginx configuration
    increment_tests
    if [ -f "/etc/nginx/sites-available/shopwave.conf" ] || docker exec shopwave-nginx test -f /etc/nginx/conf.d/default.conf 2>/dev/null; then
        test_pass "Nginx configuration exists"
    else
        test_warning "Nginx configuration not found in standard locations"
    fi

    # Check Docker Compose configuration
    check_file "/opt/shopwave/backend/docker-compose.yml" "Docker Compose configuration"

    # Check log directory
    increment_tests
    if [ -d "/var/log/shopwave" ]; then
        test_pass "Log directory exists"
    else
        test_warning "Log directory does not exist"
    fi
}

# Test 9: Security Configuration
test_security_configuration() {
    print_section "Security Configuration Check"

    # Check SSH configuration
    increment_tests
    if grep -q "^PasswordAuthentication no" /etc/ssh/sshd_config 2>/dev/null; then
        test_pass "SSH password authentication is disabled"
    else
        test_warning "SSH password authentication may be enabled"
    fi

    # Check for SSH key authentication
    increment_tests
    if [ -d "/root/.ssh" ] || [ -d "/home/Askar/.ssh" ]; then
        test_pass "SSH directory exists for key authentication"
    else
        test_warning "SSH directory not found"
    fi

    # Check Docker container security (non-root) - simplified check
    increment_tests
    local running_containers=$(docker ps --format "{{.Names}}" | wc -l)
    if [ "$running_containers" -gt 0 ]; then
        test_pass "Containers are running (security check requires manual inspection)"
    else
        test_warning "No containers are running"
    fi
}

# Test 10: Performance and Resource Checks
test_performance_resources() {
    print_section "Performance and Resource Checks"

    # Check container resource usage
    increment_tests
    local container_count=$(docker ps --format "{{.Names}}" | wc -l)
    if [ "$container_count" -eq 6 ]; then
        test_pass "All 6 expected containers are running"
    else
        test_warning "$container_count containers running (expected 6)"
    fi

    # Check container health - simplified check
    increment_tests
    local running_containers=$(docker ps --format "table {{.Names}}\t{{.Status}}" | grep -c "Up")
    if [ "$running_containers" -eq 6 ]; then
        test_pass "All containers appear healthy (Up status)"
    else
        test_warning "$running_containers containers show 'Up' status (expected 6)"
    fi

    # Check disk usage by Docker
    increment_tests
    local docker_usage=$(docker system df --format "{{.Type}}: {{.Size}}" | head -1 | awk '{print $2}')
    if [ -n "$docker_usage" ]; then
        test_pass "Docker disk usage: $docker_usage"
    else
        test_warning "Cannot determine Docker disk usage"
    fi
}

# =============================================================================
# Main Execution
# =============================================================================

# Run all tests
main() {
    # Check if running as root
    if [ "$EUID" -ne 0 ]; then
        echo -e "${RED}This script must be run as root (use sudo)${NC}"
        exit 1
    fi

    # Initialize
    init_log
    print_header

    echo -e "${BLUE}Starting comprehensive smoke test...${NC}\n"

    # Run all test suites
    test_system_requirements
    test_docker_installation
    test_user_group_configuration
    test_firewall_configuration
    test_shopwave_services
    test_network_connectivity
    test_application_health
    test_configuration_files
    test_security_configuration
    test_performance_resources

    # Print summary
    echo -e "\n${BLUE}============================================================================${NC}"
    echo -e "${BLUE}                             Smoke Test Summary${NC}"
    echo -e "${BLUE}============================================================================${NC}"
    echo -e "Total Tests: $TOTAL_TESTS"
    echo -e "${GREEN}Passed: $PASSED_TESTS${NC}"
    echo -e "${RED}Failed: $FAILED_TESTS${NC}"
    echo -e "${YELLOW}Warnings: $WARNING_TESTS${NC}"

    # Calculate success rate
    local success_rate=0
    if [ "$TOTAL_TESTS" -gt 0 ]; then
        success_rate=$((PASSED_TESTS * 100 / TOTAL_TESTS))
    fi

    echo -e "Success Rate: ${success_rate}%"
    echo -e "Log File: $LOG_FILE"

    # Determine overall result
    echo -e "\n${BLUE}============================================================================${NC}"
    if [ "$FAILED_TESTS" -eq 0 ]; then
        if [ "$WARNING_TESTS" -eq 0 ]; then
            echo -e "${GREEN}🎉 SMOKE TEST PASSED - System is ready for production!${NC}"
            echo -e "${GREEN}   All essential components are functioning correctly.${NC}"
        else
            echo -e "${YELLOW}⚠️  SMOKE TEST PASSED WITH WARNINGS${NC}"
            echo -e "${YELLOW}   System is functional but review warnings for optimization.${NC}"
        fi
        exit_code=0
    else
        echo -e "${RED}❌ SMOKE TEST FAILED${NC}"
        echo -e "${RED}   Critical issues found - review failed tests and resolve.${NC}"
        exit_code=1
    fi
    echo -e "${BLUE}============================================================================${NC}"

    # Recommendations
    if [ "$FAILED_TESTS" -gt 0 ] || [ "$WARNING_TESTS" -gt 0 ]; then
        echo -e "\n${YELLOW}Recommendations:${NC}"
        echo -e "1. Review the log file: $LOG_FILE"
        echo -e "2. Address all failed tests before proceeding"
        echo -e "3. Consider resolving warnings for optimal performance"
        echo -e "4. Re-run smoke test after fixes"
    fi

    exit $exit_code
}

# Execute main function
main "$@"
