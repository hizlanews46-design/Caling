# Private PBX & Local Lab Guide (Slice 10 §10.5, §10.12)

## 1. Local Lab (No PSTN, No Phone Numbers, No Country Approval)
Required tools on operator workstation: Docker + Docker Compose.

```bash
export TELECOM_LAB_DB_PASSWORD="<strong-random-local-password>"
export LAB_EXT_1001_PASSWORD="<strong-random-ext-1001-password>"
export LAB_EXT_1002_PASSWORD="<strong-random-ext-1002-password>"

docker compose -f telecom/docker-compose.lab.yml up -d
docker compose -f telecom/docker-compose.lab.yml ps
```

The Compose network sets `internal: true` and binds Kamailio strictly to `127.0.0.1:5060`–`5061`, preventing external relay exposure.

## 2. Running SIPp Scenarios
```bash
docker compose -f telecom/docker-compose.lab.yml --profile loadtest up -d sipp-uas
docker compose -f telecom/docker-compose.lab.yml --profile loadtest run --rm sipp-uac
```
Negative open-relay check:
```bash
docker compose -f telecom/docker-compose.lab.yml --profile loadtest run --rm \
  --entrypoint sipp sipp-uac -sf /scenarios/auth_403_relay_check.xml kamailio:5060 -m 1
```

## 3. Private Organization PBX (`private-pbx`)
1. Deploy your org-controlled Kamailio/OpenSIPS + Asterisk/FreeSWITCH behind TLS (`5061/tcp`) and SRTP.
2. Mount TLS certificates and enable mutual auth between the proxy and PBX.
3. Configure backend env vars (never commit values):
   ```text
   ENABLE_TELECOM_FRAMEWORK=true
   TELECOM_PROFILE_MODE=private-pbx
   TELECOM_SIP_SERVER=sips:<ORG_PBX_HOST>:5061
   TELECOM_TOKEN_SECRET=<MIN_32_CHARS>
   TELECOM_CDR_ENCRYPTION_KEY=<MIN_32_CHARS>
   ```
4. Map organization users to private extensions (`2000–9999`) via `NumberMappingService`.
5. Test credential rotation (`SipCredentialProvider.rotateKey()`), extension reassignment audit logs, device revocation, and PBX restart recovery before onboarding users.
