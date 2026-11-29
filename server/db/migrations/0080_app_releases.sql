CREATE TABLE IF NOT EXISTS "app_releases" (
  "id" serial PRIMARY KEY NOT NULL,
  "platform" text DEFAULT 'android-tablet' NOT NULL,
  "version_name" text NOT NULL,
  "version_code" integer NOT NULL,
  "package_name" text,
  "notes" text,
  "mandatory" boolean DEFAULT false NOT NULL,
  "object_key" text NOT NULL,
  "filename" text NOT NULL,
  "size_bytes" integer NOT NULL,
  "sha256" text NOT NULL,
  "uploaded_by" integer REFERENCES "users"("id") ON DELETE SET NULL,
  "created_at" timestamp DEFAULT now() NOT NULL
);
--> statement-breakpoint
CREATE INDEX IF NOT EXISTS "app_releases_platform_code_idx" ON "app_releases" ("platform", "version_code");
