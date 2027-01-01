CREATE TABLE "packaging_links" (
	"match_key" text PRIMARY KEY NOT NULL,
	"packaging_id" integer,
	"created_at" timestamp DEFAULT now() NOT NULL
);
--> statement-breakpoint
ALTER TABLE "packaging_lots" ADD COLUMN "unit_cost" integer;--> statement-breakpoint
ALTER TABLE "packaging_links" ADD CONSTRAINT "packaging_links_packaging_id_packaging_id_fk" FOREIGN KEY ("packaging_id") REFERENCES "public"."packaging"("id") ON DELETE cascade ON UPDATE no action;