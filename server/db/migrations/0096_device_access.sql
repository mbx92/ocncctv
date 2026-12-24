CREATE TABLE "project_access_logs" (
	"id" serial PRIMARY KEY NOT NULL,
	"product_id" integer NOT NULL,
	"access_id" integer,
	"summary" text NOT NULL,
	"actor" text NOT NULL,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL
);
--> statement-breakpoint
CREATE TABLE "project_access_passwords" (
	"id" serial PRIMARY KEY NOT NULL,
	"access_id" integer NOT NULL,
	"username" text,
	"password_enc" text NOT NULL,
	"replaced_by" text NOT NULL,
	"replaced_at" timestamp with time zone DEFAULT now() NOT NULL
);
--> statement-breakpoint
CREATE TABLE "project_accesses" (
	"id" serial PRIMARY KEY NOT NULL,
	"product_id" integer NOT NULL,
	"kind" text NOT NULL,
	"name" text NOT NULL,
	"address" text,
	"port" text,
	"username" text,
	"password_enc" text,
	"password_weak" boolean DEFAULT false NOT NULL,
	"password_cleared_at" timestamp with time zone,
	"serial_number" text,
	"location" text,
	"notes" text,
	"handover" boolean DEFAULT true NOT NULL,
	"changed_at" timestamp with time zone DEFAULT now() NOT NULL,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL
);
--> statement-breakpoint
CREATE TABLE "project_handovers" (
	"id" serial PRIMARY KEY NOT NULL,
	"product_id" integer NOT NULL,
	"number" text,
	"recipient_name" text NOT NULL,
	"recipient_role" text,
	"recipient_phone" text,
	"items" jsonb NOT NULL,
	"statements" jsonb NOT NULL,
	"keep_copy" boolean DEFAULT true NOT NULL,
	"reveal_enc" text,
	"reveal_until" timestamp with time zone,
	"token_hash" text,
	"code_hash" text,
	"code_attempts" integer DEFAULT 0 NOT NULL,
	"link_expires_at" timestamp with time zone,
	"sent_at" timestamp with time zone,
	"resend_count" integer DEFAULT 0 NOT NULL,
	"signer_name" text,
	"signature" text,
	"signed_via" text,
	"signed_at" timestamp with time zone,
	"created_by" text NOT NULL,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL
);
--> statement-breakpoint
ALTER TABLE "app_settings" ADD COLUMN "doc_style" text DEFAULT 'ringkas' NOT NULL;--> statement-breakpoint
ALTER TABLE "app_settings" ADD COLUMN "access_statements" text;--> statement-breakpoint
ALTER TABLE "app_settings" ADD COLUMN "access_link_days" integer DEFAULT 7 NOT NULL;--> statement-breakpoint
ALTER TABLE "app_settings" ADD COLUMN "access_hide_seconds" integer DEFAULT 30 NOT NULL;--> statement-breakpoint
ALTER TABLE "project_access_logs" ADD CONSTRAINT "project_access_logs_product_id_products_id_fk" FOREIGN KEY ("product_id") REFERENCES "public"."products"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "project_access_passwords" ADD CONSTRAINT "project_access_passwords_access_id_project_accesses_id_fk" FOREIGN KEY ("access_id") REFERENCES "public"."project_accesses"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "project_accesses" ADD CONSTRAINT "project_accesses_product_id_products_id_fk" FOREIGN KEY ("product_id") REFERENCES "public"."products"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "project_handovers" ADD CONSTRAINT "project_handovers_product_id_products_id_fk" FOREIGN KEY ("product_id") REFERENCES "public"."products"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
CREATE INDEX "project_access_logs_product_id_idx" ON "project_access_logs" USING btree ("product_id","id");--> statement-breakpoint
CREATE INDEX "project_access_passwords_access_id_idx" ON "project_access_passwords" USING btree ("access_id");--> statement-breakpoint
CREATE INDEX "project_accesses_product_id_idx" ON "project_accesses" USING btree ("product_id");--> statement-breakpoint
CREATE INDEX "project_handovers_product_id_idx" ON "project_handovers" USING btree ("product_id");--> statement-breakpoint
CREATE UNIQUE INDEX "project_handovers_number_uidx" ON "project_handovers" USING btree ("number");--> statement-breakpoint
CREATE UNIQUE INDEX "project_handovers_token_hash_uidx" ON "project_handovers" USING btree ("token_hash");