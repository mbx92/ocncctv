CREATE TABLE "coolify_servers" (
	"id" serial PRIMARY KEY NOT NULL,
	"uuid" text NOT NULL,
	"name" text NOT NULL,
	"token_hash" text NOT NULL,
	"token_enc" text NOT NULL,
	"cert_resolver" text DEFAULT 'letsencrypt' NOT NULL,
	"last_fetch_at" timestamp,
	"test_domains" jsonb,
	"test_until" timestamp,
	"created_at" timestamp DEFAULT now() NOT NULL
);
--> statement-breakpoint
ALTER TABLE "app_settings" ALTER COLUMN "coolify_mode" SET DEFAULT 'traefik';--> statement-breakpoint
ALTER TABLE "app_settings" ADD COLUMN "coolify_public_url" text;--> statement-breakpoint
ALTER TABLE "app_settings" ADD COLUMN "coolify_notice" jsonb;--> statement-breakpoint
ALTER TABLE "subscription_apps" ADD COLUMN "domains" jsonb;--> statement-breakpoint
ALTER TABLE "subscription_apps" ADD COLUMN "server_id" integer;--> statement-breakpoint
ALTER TABLE "subscription_apps" ADD COLUMN "route_changed_at" timestamp;--> statement-breakpoint
ALTER TABLE "subscription_apps" ADD COLUMN "route_applied_at" timestamp;--> statement-breakpoint
ALTER TABLE "subscription_service_logs" ADD COLUMN "applied_seconds" integer;--> statement-breakpoint
CREATE UNIQUE INDEX "coolify_servers_uuid_uidx" ON "coolify_servers" USING btree ("uuid");--> statement-breakpoint
CREATE UNIQUE INDEX "coolify_servers_token_hash_uidx" ON "coolify_servers" USING btree ("token_hash");--> statement-breakpoint
ALTER TABLE "subscription_apps" ADD CONSTRAINT "subscription_apps_server_id_coolify_servers_id_fk" FOREIGN KEY ("server_id") REFERENCES "public"."coolify_servers"("id") ON DELETE set null ON UPDATE no action;--> statement-breakpoint
-- Cara Traefik jadi bawaan selama Coolify belum pernah diatur.
UPDATE "app_settings" SET "coolify_mode" = 'traefik' WHERE "coolify_base_url" IS NULL;
