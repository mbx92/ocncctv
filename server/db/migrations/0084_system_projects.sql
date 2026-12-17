CREATE TYPE "public"."recurring_cycle" AS ENUM('monthly', 'yearly');--> statement-breakpoint
CREATE TYPE "public"."system_project_stage" AS ENUM('prospect', 'quote', 'deal', 'development', 'uat', 'handover', 'maintenance', 'lost', 'cancelled');--> statement-breakpoint
CREATE TYPE "public"."system_quote_status" AS ENUM('draft', 'sent', 'approved', 'replaced', 'rejected');--> statement-breakpoint
CREATE TABLE "system_module_template_roles" (
	"id" serial PRIMARY KEY NOT NULL,
	"template_id" integer NOT NULL,
	"role_id" integer NOT NULL,
	"days" real DEFAULT 1 NOT NULL,
	"sort_order" integer DEFAULT 0 NOT NULL
);
--> statement-breakpoint
CREATE TABLE "system_module_templates" (
	"id" serial PRIMARY KEY NOT NULL,
	"name" text NOT NULL,
	"category" text,
	"description" text,
	"created_at" timestamp DEFAULT now() NOT NULL
);
--> statement-breakpoint
CREATE TABLE "system_projects" (
	"id" serial PRIMARY KEY NOT NULL,
	"name" text NOT NULL,
	"customer_name" text NOT NULL,
	"customer_contact" text,
	"customer_address" text,
	"pic_name" text,
	"kind" text,
	"description" text,
	"stage" "system_project_stage" DEFAULT 'prospect' NOT NULL,
	"estimated_value" integer,
	"next_action" text,
	"next_action_date" date,
	"contract_number" text,
	"started_at" date,
	"target_handover_at" date,
	"handover_at" date,
	"team" text,
	"notes" text,
	"created_at" timestamp DEFAULT now() NOT NULL,
	"updated_at" timestamp DEFAULT now() NOT NULL
);
--> statement-breakpoint
CREATE TABLE "system_quote_fixed_items" (
	"id" serial PRIMARY KEY NOT NULL,
	"quote_id" integer NOT NULL,
	"name" text NOT NULL,
	"amount" integer DEFAULT 0 NOT NULL,
	"sort_order" integer DEFAULT 0 NOT NULL
);
--> statement-breakpoint
CREATE TABLE "system_quote_module_roles" (
	"id" serial PRIMARY KEY NOT NULL,
	"module_id" integer NOT NULL,
	"role_id" integer,
	"role_name" text NOT NULL,
	"days" real DEFAULT 1 NOT NULL,
	"day_rate" integer DEFAULT 0 NOT NULL,
	"day_cost" integer,
	"sort_order" integer DEFAULT 0 NOT NULL
);
--> statement-breakpoint
CREATE TABLE "system_quote_modules" (
	"id" serial PRIMARY KEY NOT NULL,
	"quote_id" integer NOT NULL,
	"template_id" integer,
	"name" text NOT NULL,
	"description" text,
	"sort_order" integer DEFAULT 0 NOT NULL
);
--> statement-breakpoint
CREATE TABLE "system_quote_recurring_items" (
	"id" serial PRIMARY KEY NOT NULL,
	"quote_id" integer NOT NULL,
	"name" text NOT NULL,
	"description" text,
	"amount" integer DEFAULT 0 NOT NULL,
	"cost_amount" integer,
	"sort_order" integer DEFAULT 0 NOT NULL
);
--> statement-breakpoint
CREATE TABLE "system_quote_terms" (
	"id" serial PRIMARY KEY NOT NULL,
	"quote_id" integer NOT NULL,
	"label" text NOT NULL,
	"trigger" text,
	"percent" real DEFAULT 0 NOT NULL,
	"sort_order" integer DEFAULT 0 NOT NULL
);
--> statement-breakpoint
CREATE TABLE "system_quotes" (
	"id" serial PRIMARY KEY NOT NULL,
	"project_id" integer NOT NULL,
	"number" text NOT NULL,
	"version" integer DEFAULT 1 NOT NULL,
	"status" "system_quote_status" DEFAULT 'draft' NOT NULL,
	"valid_until" date,
	"recurring_cycle" "recurring_cycle" DEFAULT 'monthly' NOT NULL,
	"discount" integer DEFAULT 0 NOT NULL,
	"change_note" text,
	"terms" text,
	"sent_at" timestamp,
	"approved_at" timestamp,
	"created_at" timestamp DEFAULT now() NOT NULL,
	"updated_at" timestamp DEFAULT now() NOT NULL
);
--> statement-breakpoint
CREATE TABLE "system_roles" (
	"id" serial PRIMARY KEY NOT NULL,
	"name" text NOT NULL,
	"description" text,
	"day_rate" integer DEFAULT 0 NOT NULL,
	"day_cost" integer,
	"active" boolean DEFAULT true NOT NULL,
	"sort_order" integer DEFAULT 0 NOT NULL,
	"created_at" timestamp DEFAULT now() NOT NULL
);
--> statement-breakpoint
ALTER TABLE "app_settings" ADD COLUMN "system_default_role_id" integer;--> statement-breakpoint
ALTER TABLE "app_settings" ADD COLUMN "system_subtotal_rounding" integer DEFAULT 0 NOT NULL;--> statement-breakpoint
ALTER TABLE "app_settings" ADD COLUMN "system_hours_per_day" integer DEFAULT 8 NOT NULL;--> statement-breakpoint
ALTER TABLE "system_module_template_roles" ADD CONSTRAINT "system_module_template_roles_template_id_system_module_templates_id_fk" FOREIGN KEY ("template_id") REFERENCES "public"."system_module_templates"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "system_module_template_roles" ADD CONSTRAINT "system_module_template_roles_role_id_system_roles_id_fk" FOREIGN KEY ("role_id") REFERENCES "public"."system_roles"("id") ON DELETE restrict ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "system_quote_fixed_items" ADD CONSTRAINT "system_quote_fixed_items_quote_id_system_quotes_id_fk" FOREIGN KEY ("quote_id") REFERENCES "public"."system_quotes"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "system_quote_module_roles" ADD CONSTRAINT "system_quote_module_roles_module_id_system_quote_modules_id_fk" FOREIGN KEY ("module_id") REFERENCES "public"."system_quote_modules"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "system_quote_module_roles" ADD CONSTRAINT "system_quote_module_roles_role_id_system_roles_id_fk" FOREIGN KEY ("role_id") REFERENCES "public"."system_roles"("id") ON DELETE set null ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "system_quote_modules" ADD CONSTRAINT "system_quote_modules_quote_id_system_quotes_id_fk" FOREIGN KEY ("quote_id") REFERENCES "public"."system_quotes"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "system_quote_modules" ADD CONSTRAINT "system_quote_modules_template_id_system_module_templates_id_fk" FOREIGN KEY ("template_id") REFERENCES "public"."system_module_templates"("id") ON DELETE set null ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "system_quote_recurring_items" ADD CONSTRAINT "system_quote_recurring_items_quote_id_system_quotes_id_fk" FOREIGN KEY ("quote_id") REFERENCES "public"."system_quotes"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "system_quote_terms" ADD CONSTRAINT "system_quote_terms_quote_id_system_quotes_id_fk" FOREIGN KEY ("quote_id") REFERENCES "public"."system_quotes"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "system_quotes" ADD CONSTRAINT "system_quotes_project_id_system_projects_id_fk" FOREIGN KEY ("project_id") REFERENCES "public"."system_projects"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
CREATE INDEX "system_module_template_roles_template_id_idx" ON "system_module_template_roles" USING btree ("template_id");--> statement-breakpoint
CREATE INDEX "system_projects_stage_idx" ON "system_projects" USING btree ("stage");--> statement-breakpoint
CREATE INDEX "system_quote_fixed_items_quote_id_idx" ON "system_quote_fixed_items" USING btree ("quote_id");--> statement-breakpoint
CREATE INDEX "system_quote_module_roles_module_id_idx" ON "system_quote_module_roles" USING btree ("module_id");--> statement-breakpoint
CREATE INDEX "system_quote_modules_quote_id_idx" ON "system_quote_modules" USING btree ("quote_id");--> statement-breakpoint
CREATE INDEX "system_quote_recurring_items_quote_id_idx" ON "system_quote_recurring_items" USING btree ("quote_id");--> statement-breakpoint
CREATE INDEX "system_quote_terms_quote_id_idx" ON "system_quote_terms" USING btree ("quote_id");--> statement-breakpoint
CREATE INDEX "system_quotes_project_id_idx" ON "system_quotes" USING btree ("project_id");--> statement-breakpoint
CREATE UNIQUE INDEX "system_quotes_number_version_uidx" ON "system_quotes" USING btree ("number","version");--> statement-breakpoint
INSERT INTO "system_roles" ("name", "description", "day_rate", "day_cost", "active", "sort_order") VALUES
	('Developer', 'Pemrograman backend & frontend', 1000000, 500000, true, 1),
	('UI/UX Designer', 'Desain antarmuka & alur pengguna', 800000, 400000, true, 2),
	('Analis sistem', 'Analisis kebutuhan & desain sistem', 900000, 450000, true, 3),
	('QA / Tester', 'Pengujian & UAT', 600000, 300000, true, 4),
	('Project manager', 'Koordinasi proyek', 750000, NULL, false, 5);
