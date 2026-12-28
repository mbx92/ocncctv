CREATE TABLE "system_voided_invoices" (
	"id" serial PRIMARY KEY NOT NULL,
	"project_id" integer NOT NULL,
	"payment_id" integer NOT NULL,
	"invoice_number" text NOT NULL,
	"receipt_number" text,
	"label" text NOT NULL,
	"amount" integer NOT NULL,
	"invoiced_at" date,
	"voided_at" timestamp DEFAULT now() NOT NULL
);
--> statement-breakpoint
CREATE UNIQUE INDEX "system_voided_invoices_invoice_uidx" ON "system_voided_invoices" USING btree ("invoice_number");