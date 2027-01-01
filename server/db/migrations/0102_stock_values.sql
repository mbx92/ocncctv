CREATE TABLE "stock_values" (
	"date" date PRIMARY KEY NOT NULL,
	"goods" integer DEFAULT 0 NOT NULL,
	"supplies" integer DEFAULT 0 NOT NULL,
	"updated_at" timestamp with time zone DEFAULT now() NOT NULL
);
