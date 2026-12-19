INSERT INTO "expense_categories" ("key", "name", "is_system", "sort_order", "color")
SELECT 'commission', 'Komisi', true, 87, '#0891b2'
WHERE NOT EXISTS (
  SELECT 1 FROM "expense_categories" WHERE "key" = 'commission' OR lower("name") = 'komisi'
);
