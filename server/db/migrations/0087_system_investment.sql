CREATE TABLE "system_investment_returns" (
	"id" serial PRIMARY KEY NOT NULL,
	"project_id" integer NOT NULL,
	"date" date NOT NULL,
	"amount" integer DEFAULT 0 NOT NULL,
	"kind" text DEFAULT 'profit_share' NOT NULL,
	"period" text,
	"notes" text,
	"created_at" timestamp DEFAULT now() NOT NULL
);
--> statement-breakpoint
ALTER TABLE "system_projects" ADD COLUMN "business_model" text DEFAULT 'sale' NOT NULL;--> statement-breakpoint
ALTER TABLE "system_projects" ADD COLUMN "partner_terms" text;--> statement-breakpoint
ALTER TABLE "system_projects" ADD COLUMN "labor_value" integer;--> statement-breakpoint
ALTER TABLE "system_investment_returns" ADD CONSTRAINT "system_investment_returns_project_id_system_projects_id_fk" FOREIGN KEY ("project_id") REFERENCES "public"."system_projects"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
CREATE INDEX "system_investment_returns_project_id_idx" ON "system_investment_returns" USING btree ("project_id");--> statement-breakpoint
CREATE INDEX "system_investment_returns_date_idx" ON "system_investment_returns" USING btree ("date");