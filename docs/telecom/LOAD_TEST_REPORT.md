# Telecom Local Lab Load-Test Report (Slice 10 §10.13)

- **Status:** `UNVERIFIED — PENDING DOCKER + SIPp`
- **Date recorded:** `2026-12-20`
- **Reason:** Docker, Kamailio, Asterisk, RTPengine, and SIPp are not installed in this build sandbox. No synthetic or fabricated load-test metrics are recorded here.

## Commands to Run on a Docker-Capable Host
```bash
export TELECOM_LAB_DB_PASSWORD="<local-password>"
export LAB_EXT_1001_PASSWORD="<local-ext-1001-password>"
export LAB_EXT_1002_PASSWORD="<local-ext-1002-password>"

docker compose -f telecom/docker-compose.lab.yml up -d
docker compose -f telecom/docker-compose.lab.yml --profile loadtest up -d sipp-uas
docker compose -f telecom/docker-compose.lab.yml --profile loadtest run --rm sipp-uac \
  -sf /scenarios/register_call.xml kamailio:5060 -m 100 -l 10 -r 5 -trace_stat -trace_err
```

## Capture Checklist (Fill In After Executing)
- [ ] Total calls attempted / succeeded / failed
- [ ] 100 / 180 / 200 / 401 / 403 / 404 / 486 response counts
- [ ] Retransmission count & timeout count
- [ ] Call setup latency p50 / p95 / p99
- [ ] Kamailio / Asterisk / RTPengine peak CPU and RSS
- [ ] Open-relay negative test (`auth_403_relay_check.xml`) returned `403` / `407`
- [ ] CDR row count matches completed calls, with encrypted payloads and zero plaintext phone numbers
