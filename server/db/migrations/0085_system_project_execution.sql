CREATE TABLE "system_change_requests" (
	"id" serial PRIMARY KEY NOT NULL,
	"project_id" integer NOT NULL,
	"seq" integer DEFAULT 1 NOT NULL,
	"title" text NOT NULL,
	"description" text,
	"days" real,
	"amount" integer DEFAULT 0 NOT NULL,
	"status" text DEFAULT 'proposed' NOT NULL,
	"requested_by" text,
	"decided_at" date,
	"created_at" timestamp DEFAULT now() NOT NULL
);
--> statement-breakpoint
CREATE TABLE "system_project_documents" (
	"id" serial PRIMARY KEY NOT NULL,
	"project_id" integer NOT NULL,
	"title" text NOT NULL,
	"kind" text DEFAULT 'other' NOT NULL,
	"url" text,
	"filename" text,
	"object_key" text,
	"size_bytes" integer,
	"content_type" text,
	"created_at" timestamp DEFAULT now() NOT NULL
);
--> statement-breakpoint
CREATE TABLE "system_project_modules" (
	"id" serial PRIMARY KEY NOT NULL,
	"project_id" integer NOT NULL,
	"change_request_id" integer,
	"name" text NOT NULL,
	"description" text,
	"price" integer DEFAULT 0 NOT NULL,
	"days" real DEFAULT 0 NOT NULL,
	"progress" integer DEFAULT 0 NOT NULL,
	"assignee" text,
	"sort_order" integer DEFAULT 0 NOT NULL,
	"updated_at" timestamp DEFAULT now() NOT NULL
);
--> statement-breakpoint
CREATE TABLE "system_project_payments" (
	"id" serial PRIMARY KEY NOT NULL,
	"project_id" integer NOT NULL,
	"quote_id" integer,
	"change_request_id" integer,
	"label" text NOT NULL,
	"trigger" text,
	"percent" real,
	"amount" integer DEFAULT 0 NOT NULL,
	"status" text DEFAULT 'planned' NOT NULL,
	"due_date" date,
	"invoice_number" text,
	"invoiced_at" date,
	"paid_at" date,
	"paid_method" text,
	"receipt_number" text,
	"notes" text,
	"sort_order" integer DEFAULT 0 NOT NULL,
	"created_at" timestamp DEFAULT now() NOT NULL
);
--> statement-breakpoint
CREATE TABLE "system_share_links" (
	"id" serial PRIMARY KEY NOT NULL,
	"kind" text NOT NULL,
	"ref_id" integer NOT NULL,
	"token" text NOT NULL,
	"expires_at" timestamp NOT NULL,
	"created_at" timestamp DEFAULT now() NOT NULL
);
--> statement-breakpoint
ALTER TABLE "expenses" ADD COLUMN "system_project_id" integer;--> statement-breakpoint
ALTER TABLE "system_change_requests" ADD CONSTRAINT "system_change_requests_project_id_system_projects_id_fk" FOREIGN KEY ("project_id") REFERENCES "public"."system_projects"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "system_project_documents" ADD CONSTRAINT "system_project_documents_project_id_system_projects_id_fk" FOREIGN KEY ("project_id") REFERENCES "public"."system_projects"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "system_project_modules" ADD CONSTRAINT "system_project_modules_project_id_system_projects_id_fk" FOREIGN KEY ("project_id") REFERENCES "public"."system_projects"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "system_project_modules" ADD CONSTRAINT "system_project_modules_change_request_id_system_change_requests_id_fk" FOREIGN KEY ("change_request_id") REFERENCES "public"."system_change_requests"("id") ON DELETE set null ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "system_project_payments" ADD CONSTRAINT "system_project_payments_project_id_system_projects_id_fk" FOREIGN KEY ("project_id") REFERENCES "public"."system_projects"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "system_project_payments" ADD CONSTRAINT "system_project_payments_quote_id_system_quotes_id_fk" FOREIGN KEY ("quote_id") REFERENCES "public"."system_quotes"("id") ON DELETE set null ON UPDATE no action;--> statement-breakpoint
CREATE INDEX "system_change_requests_project_id_idx" ON "system_change_requests" USING btree ("project_id");--> statement-breakpoint
CREATE INDEX "system_project_documents_project_id_idx" ON "system_project_documents" USING btree ("project_id");--> statement-breakpoint
CREATE INDEX "system_project_modules_project_id_idx" ON "system_project_modules" USING btree ("project_id");--> statement-breakpoint
CREATE INDEX "system_project_payments_project_id_idx" ON "system_project_payments" USING btree ("project_id");--> statement-breakpoint
CREATE UNIQUE INDEX "system_project_payments_invoice_uidx" ON "system_project_payments" USING btree ("invoice_number");--> statement-breakpoint
CREATE UNIQUE INDEX "system_project_payments_receipt_uidx" ON "system_project_payments" USING btree ("receipt_number");--> statement-breakpoint
CREATE UNIQUE INDEX "system_share_links_token_uidx" ON "system_share_links" USING btree ("token");--> statement-breakpoint
CREATE INDEX "system_share_links_kind_ref_idx" ON "system_share_links" USING btree ("kind","ref_id");--> statement-breakpoint
ALTER TABLE "expenses" ADD CONSTRAINT "expenses_system_project_id_system_projects_id_fk" FOREIGN KEY ("system_project_id") REFERENCES "public"."system_projects"("id") ON DELETE set null ON UPDATE no action;--> statement-breakpoint
CREATE INDEX "expenses_system_project_id_idx" ON "expenses" USING btree ("system_project_id");