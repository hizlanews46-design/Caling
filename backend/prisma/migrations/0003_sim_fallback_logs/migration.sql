-- Additive migration: per-user SIM fallback event log for mobile dialer handoffs.
-- Does not alter existing tables or the immutable CPaaS cdrs audit trail.

CREATE TABLE "sim_fallback_logs" (
    "id" UUID NOT NULL,
    "user_id" UUID NOT NULL,
    "destination" TEXT NOT NULL,
    "reason" TEXT NOT NULL,
    "transport_from" TEXT NOT NULL DEFAULT 'VOIP',
    "created_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "sim_fallback_logs_pkey" PRIMARY KEY ("id")
);

CREATE INDEX "sim_fallback_logs_user_id_created_at_idx" ON "sim_fallback_logs"("user_id", "created_at");

ALTER TABLE "sim_fallback_logs" ADD CONSTRAINT "sim_fallback_logs_user_id_fkey"
    FOREIGN KEY ("user_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE CASCADE;
