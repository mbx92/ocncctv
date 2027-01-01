CREATE TABLE "customer_distinct" (
	"a_id" integer NOT NULL,
	"b_id" integer NOT NULL
);
--> statement-breakpoint
CREATE TABLE "customers" (
	"id" serial PRIMARY KEY NOT NULL,
	"name" text NOT NULL,
	"name_key" text NOT NULL,
	"contact_name" text,
	"phone" text,
	"address" text,
	"payer_names" jsonb DEFAULT '[]'::jsonb NOT NULL,
	"notes" text,
	"archived_at" timestamp with time zone,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL
);
--> statement-breakpoint
ALTER TABLE "calendar_events" ADD COLUMN "customer_id" integer;--> statement-breakpoint
ALTER TABLE "custom_orders" ADD COLUMN "customer_id" integer;--> statement-breakpoint
ALTER TABLE "products" ADD COLUMN "customer_id" integer;--> statement-breakpoint
ALTER TABLE "subscriptions" ADD COLUMN "customer_id" integer;--> statement-breakpoint
ALTER TABLE "system_projects" ADD COLUMN "customer_id" integer;--> statement-breakpoint
ALTER TABLE "customer_distinct" ADD CONSTRAINT "customer_distinct_a_id_customers_id_fk" FOREIGN KEY ("a_id") REFERENCES "public"."customers"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "customer_distinct" ADD CONSTRAINT "customer_distinct_b_id_customers_id_fk" FOREIGN KEY ("b_id") REFERENCES "public"."customers"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
CREATE UNIQUE INDEX "customer_distinct_pair_uidx" ON "customer_distinct" USING btree ("a_id","b_id");--> statement-breakpoint
CREATE UNIQUE INDEX "customers_name_key_uidx" ON "customers" USING btree ("name_key");--> statement-breakpoint
ALTER TABLE "calendar_events" ADD CONSTRAINT "calendar_events_customer_id_customers_id_fk" FOREIGN KEY ("customer_id") REFERENCES "public"."customers"("id") ON DELETE set null ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "custom_orders" ADD CONSTRAINT "custom_orders_customer_id_customers_id_fk" FOREIGN KEY ("customer_id") REFERENCES "public"."customers"("id") ON DELETE set null ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "products" ADD CONSTRAINT "products_customer_id_customers_id_fk" FOREIGN KEY ("customer_id") REFERENCES "public"."customers"("id") ON DELETE set null ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "subscriptions" ADD CONSTRAINT "subscriptions_customer_id_customers_id_fk" FOREIGN KEY ("customer_id") REFERENCES "public"."customers"("id") ON DELETE set null ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "system_projects" ADD CONSTRAINT "system_projects_customer_id_customers_id_fk" FOREIGN KEY ("customer_id") REFERENCES "public"."customers"("id") ON DELETE set null ON UPDATE no action;