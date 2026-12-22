# Telecom Backup, Restore & Rotation Guide (Slice 10 §10.12, §10.13)

## 1. PostgreSQL Backup (Encrypted Telecom Config & Minimized CDR)
```bash
pg_dump --format=custom --no-owner "$DIRECT_URL" > telecom_backup_$(date +%F).dump
```
Store backups encrypted off-host with restricted IAM access. Never commit dumps to git.

## 2. Restore Drill
```bash
pg_restore --clean --if-exists --no-owner -d "$TARGET_DIRECT_URL" telecom_backup_<DATE>.dump
```
Verify row counts, schema version, and CDR decryption with `TELECOM_CDR_ENCRYPTION_KEY`.

## 3. Credential Rotation
1. **Call authorization signing secret:** Update `TELECOM_TOKEN_SECRET` (or invoke `SipCredentialProvider.rotateKey()`), allow short overlap for active 60s tokens, then retire the previous key version.
2. **SIP trunk / extension secrets:** Rotate in secret store, restart Asterisk/Kamailio gracefully, and verify `401` rejection for old credentials and `200` for new credentials.
3. **Device compromise:** Call `POST /api/telecom/devices/:deviceId/revoke` to immediately invalidate that device's telecom authorization.

## 4. Rollback
Set `ENABLE_TELECOM_FRAMEWORK=false` (or `TELECOM_PROFILE_MODE=disabled`) and restart the backend. Core offline mesh, Internet messaging, and WebRTC calls remain unaffected.
