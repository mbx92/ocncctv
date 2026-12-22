CREATE TABLE "coolify_app_logs" (
	"id" serial PRIMARY KEY NOT NULL,
	"uuid" text NOT NULL,
	"action" text NOT NULL,
	"actor" text NOT NULL,
	"created_at" timestamp DEFAULT now() NOT NULL
);
--> statement-breakpoint
CREATE TABLE "coolify_own_apps" (
	"uuid" text PRIMARY KEY NOT NULL,
	"created_at" timestamp DEFAULT now() NOT NULL
);
--> statement-breakpoint
CREATE INDEX "coolify_app_logs_uuid_idx" ON "coolify_app_logs" USING btree ("uuid","id");