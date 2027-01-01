CREATE TABLE "stock_count_lines" (
	"id" serial PRIMARY KEY NOT NULL,
	"count_id" integer NOT NULL,
	"item_type" text NOT NULL,
	"item_id" integer NOT NULL,
	"name" text NOT NULL,
	"unit" text NOT NULL,
	"price_per_unit" integer DEFAULT 0 NOT NULL,
	"before" integer NOT NULL,
	"counted" integer NOT NULL,
	"is_new" boolean DEFAULT false NOT NULL
);
--> statement-breakpoint
CREATE TABLE "stock_counts" (
	"id" serial PRIMARY KEY NOT NULL,
	"date" date NOT NULL,
	"note" text,
	"username" text,
	"created_at" timestamp DEFAULT now() NOT NULL
);
--> statement-breakpoint
ALTER TABLE "packaging_lot_moves" ADD COLUMN "stock_count_id" integer;--> statement-breakpoint
ALTER TABLE "stock_count_lines" ADD CONSTRAINT "stock_count_lines_count_id_stock_counts_id_fk" FOREIGN KEY ("count_id") REFERENCES "public"."stock_counts"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
CREATE INDEX "stock_count_lines_count_id_idx" ON "stock_count_lines" USING btree ("count_id");--> statement-breakpoint
ALTER TABLE "packaging_lot_moves" ADD CONSTRAINT "packaging_lot_moves_stock_count_id_stock_counts_id_fk" FOREIGN KEY ("stock_count_id") REFERENCES "public"."stock_counts"("id") ON DELETE set null ON UPDATE no action;