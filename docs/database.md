# Database setup

Use a new Supabase project for self-hosting. The hosted deployment uses five tables in public, UUID primary keys defaulting to gen_random_uuid(), user_id UUID NOT NULL defaulting to auth.uid() referencing auth.users(id), and created_at timestamptz defaulting to now(). Do not copy production rows or credentials.

| Table | Additional columns |
| --- | --- |
| components | name text NOT NULL, category text, qty text, location text, notes text, min_qty integer DEFAULT 0 |
| projects | name text NOT NULL, status text, parts jsonb DEFAULT '[]' |
| buylist | name text NOT NULL, qty integer DEFAULT 1, category text, for_project text, status text DEFAULT 'pending' |
| builds | title text NOT NULL, notes text, parts_used text, photo_path text |
| movements | component_id uuid referencing components(id), component_name text NOT NULL, delta integer NOT NULL, reason text, project_name text, note text |

Project parts are JSON objects with componentId (UUID) and need (quantity).

Enable RLS on every table. For authenticated users, policies must enforce auth.uid() = user_id in USING and WITH CHECK for applicable operations. Restrict grants to required operations. Ensure referenced components belong to the same user; test cross-account references separately. Enable email authentication and configure allowed redirects. Create a private build-photos bucket, with read, insert and delete policies limited to paths whose first folder matches auth.uid()::text. Never make the bucket public.

This is a schema reference, not a tested installation migration. Validate the fresh schema, auth configuration and two-user isolation before a public deployment.
