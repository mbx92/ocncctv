CREATE TABLE "mcp_grants" (
	"id" serial PRIMARY KEY NOT NULL,
	"user_id" integer NOT NULL,
	"client_name" text NOT NULL,
	"client_hash" text NOT NULL,
	"can_write" boolean DEFAULT false NOT NULL,
	"code_hash" text,
	"code_challenge" text,
	"redirect_uri" text,
	"code_expires_at" timestamp with time zone,
	"access_hash" text,
	"access_expires_at" timestamp with time zone,
	"refresh_hash" text,
	"previous_refresh_hash" text,
	"refreshed_at" timestamp with time zone,
	"refresh_expires_at" timestamp with time zone,
	"last_used_at" timestamp with time zone,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL
);
--> statement-breakpoint
ALTER TABLE "mcp_grants" ADD CONSTRAINT "mcp_grants_user_id_users_id_fk" FOREIGN KEY ("user_id") REFERENCES "public"."users"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
CREATE INDEX "mcp_grants_user_id_idx" ON "mcp_grants" USING btree ("user_id");--> statement-breakpoint
CREATE UNIQUE INDEX "mcp_grants_code_hash_uidx" ON "mcp_grants" USING btree ("code_hash");--> statement-breakpoint
CREATE UNIQUE INDEX "mcp_grants_access_hash_uidx" ON "mcp_grants" USING btree ("access_hash");--> statement-breakpoint
CREATE UNIQUE INDEX "mcp_grants_refresh_hash_uidx" ON "mcp_grants" USING btree ("refresh_hash");--> statement-breakpoint
CREATE INDEX "mcp_grants_previous_refresh_hash_idx" ON "mcp_grants" USING btree ("previous_refresh_hash");