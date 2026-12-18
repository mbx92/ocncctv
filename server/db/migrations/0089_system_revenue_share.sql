ALTER TABLE "expenses" ADD COLUMN "system_cost_kind" text;--> statement-breakpoint
ALTER TABLE "system_projects" ADD COLUMN "revenue_share" jsonb;--> statement-breakpoint
INSERT INTO "expense_categories" ("key", "name", "is_system", "sort_order", "color")
SELECT 'partner_share', 'Bagi hasil rekan', true, 86, '#7c3aed'
WHERE NOT EXISTS (SELECT 1 FROM "expense_categories" WHERE "key" = 'partner_share');
