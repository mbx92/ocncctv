CREATE TABLE "subscription_invoice_lines" (
	"id" serial PRIMARY KEY NOT NULL,
	"invoice_id" integer NOT NULL,
	"subscription_id" integer,
	"period_index" integer NOT NULL,
	"period_start" date NOT NULL,
	"period_end" date NOT NULL,
	"name" text NOT NULL,
	"description" text,
	"amount" integer DEFAULT 0 NOT NULL,
	"sort_order" integer DEFAULT 0 NOT NULL
);
--> statement-breakpoint
CREATE TABLE "subscription_invoices" (
	"id" serial PRIMARY KEY NOT NULL,
	"number" text NOT NULL,
	"customer_key" text NOT NULL,
	"customer_name" text NOT NULL,
	"issue_date" date NOT NULL,
	"due_date" date NOT NULL,
	"total" integer DEFAULT 0 NOT NULL,
	"status" text DEFAULT 'unpaid' NOT NULL,
	"paid_at" date,
	"paid_method" text,
	"receipt_number" text,
	"voided_at" timestamp,
	"created_at" timestamp DEFAULT now() NOT NULL
);
--> statement-breakpoint
CREATE TABLE "subscription_items" (
	"id" serial PRIMARY KEY NOT NULL,
	"subscription_id" integer NOT NULL,
	"name" text NOT NULL,
	"description" text,
	"amount" integer DEFAULT 0 NOT NULL,
	"cost_amount" integer DEFAULT 0 NOT NULL,
	"sort_order" integer DEFAULT 0 NOT NULL
);
--> statement-breakpoint
CREATE TABLE "subscription_rate_changes" (
	"id" serial PRIMARY KEY NOT NULL,
	"subscription_id" integer NOT NULL,
	"effective_from" date NOT NULL,
	"notice_date" date NOT NULL,
	"old_amount" integer DEFAULT 0 NOT NULL,
	"new_amount" integer DEFAULT 0 NOT NULL,
	"old_items" jsonb NOT NULL,
	"new_items" jsonb NOT NULL,
	"reason" text,
	"status" text DEFAULT 'scheduled' NOT NULL,
	"applied_at" timestamp,
	"created_at" timestamp DEFAULT now() NOT NULL
);
--> statement-breakpoint
CREATE TABLE "subscriptions" (
	"id" serial PRIMARY KEY NOT NULL,
	"project_id" integer,
	"name" text NOT NULL,
	"customer_name" text NOT NULL,
	"customer_contact" text,
	"cycle" "recurring_cycle" DEFAULT 'monthly' NOT NULL,
	"anchor_date" date NOT NULL,
	"periods_billed" integer DEFAULT 0 NOT NULL,
	"status" text DEFAULT 'active' NOT NULL,
	"end_date" date,
	"notes" text,
	"created_at" timestamp DEFAULT now() NOT NULL,
	"updated_at" timestamp DEFAULT now() NOT NULL
);
--> statement-breakpoint
ALTER TABLE "subscription_invoice_lines" ADD CONSTRAINT "subscription_invoice_lines_invoice_id_subscription_invoices_id_fk" FOREIGN KEY ("invoice_id") REFERENCES "public"."subscription_invoices"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "subscription_invoice_lines" ADD CONSTRAINT "subscription_invoice_lines_subscription_id_subscriptions_id_fk" FOREIGN KEY ("subscription_id") REFERENCES "public"."subscriptions"("id") ON DELETE set null ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "subscription_items" ADD CONSTRAINT "subscription_items_subscription_id_subscriptions_id_fk" FOREIGN KEY ("subscription_id") REFERENCES "public"."subscriptions"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "subscription_rate_changes" ADD CONSTRAINT "subscription_rate_changes_subscription_id_subscriptions_id_fk" FOREIGN KEY ("subscription_id") REFERENCES "public"."subscriptions"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "subscriptions" ADD CONSTRAINT "subscriptions_project_id_system_projects_id_fk" FOREIGN KEY ("project_id") REFERENCES "public"."system_projects"("id") ON DELETE set null ON UPDATE no action;--> statement-breakpoint
CREATE INDEX "subscription_invoice_lines_invoice_id_idx" ON "subscription_invoice_lines" USING btree ("invoice_id");--> statement-breakpoint
CREATE INDEX "subscription_invoice_lines_sub_period_idx" ON "subscription_invoice_lines" USING btree ("subscription_id","period_index");--> statement-breakpoint
CREATE UNIQUE INDEX "subscription_invoices_number_uidx" ON "subscription_invoices" USING btree ("number");--> statement-breakpoint
CREATE UNIQUE INDEX "subscription_invoices_receipt_uidx" ON "subscription_invoices" USING btree ("receipt_number");--> statement-breakpoint
CREATE INDEX "subscription_invoices_due_idx" ON "subscription_invoices" USING btree ("due_date");--> statement-breakpoint
CREATE INDEX "subscription_invoices_customer_due_idx" ON "subscription_invoices" USING btree ("customer_key","due_date");--> statement-breakpoint
CREATE INDEX "subscription_items_subscription_id_idx" ON "subscription_items" USING btree ("subscription_id");--> statement-breakpoint
CREATE INDEX "subscription_rate_changes_subscription_id_idx" ON "subscription_rate_changes" USING btree ("subscription_id");--> statement-breakpoint
CREATE INDEX "subscriptions_project_id_idx" ON "subscriptions" USING btree ("project_id");--> statement-breakpoint
CREATE INDEX "subscriptions_status_idx" ON "subscriptions" USING btree ("status");