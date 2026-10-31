-- Create monitoring table
CREATE TABLE IF NOT EXISTS sms_checks (
    id SERIAL PRIMARY KEY,
    checked_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    service VARCHAR(64) NOT NULL,
    status VARCHAR(16) NOT NULL,
    http_code INT,
    latency_ms INT,
    response_time_ms INT,
    message TEXT
);

CREATE INDEX IF NOT EXISTS idx_sms_checks_service_time ON sms_checks(service, checked_at DESC);
CREATE INDEX IF NOT EXISTS idx_sms_checks_status_time ON sms_checks(status, checked_at DESC);

-- Create DNS checks table
CREATE TABLE IF NOT EXISTS dns_checks (
    id SERIAL PRIMARY KEY,
    checked_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    domain VARCHAR(128) NOT NULL,
    expected_ip VARCHAR(64) NOT NULL,
    isp_name VARCHAR(64) NOT NULL,
    dns_server VARCHAR(64) NOT NULL,
    resolved_ip VARCHAR(64),
    status VARCHAR(16) NOT NULL,
    message TEXT
);

CREATE INDEX IF NOT EXISTS idx_dns_checks_isp_time ON dns_checks(isp_name, checked_at DESC);
CREATE INDEX IF NOT EXISTS idx_dns_checks_status_time ON dns_checks(status, checked_at DESC);
