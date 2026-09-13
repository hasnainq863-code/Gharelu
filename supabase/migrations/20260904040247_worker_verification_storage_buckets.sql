-- Servly worker verification storage.
--
-- Private identity evidence:
--   worker-verification
--
-- Public professional worker photos:
--   worker-profile-photos
--
-- Uploads are performed only by the authenticated Servly Edge Function
-- using the service role. Clients do not receive direct write policies.

insert into storage.buckets (
  id,
  name,
  public,
  file_size_limit,
  allowed_mime_types
)
values
  (
    'worker-verification',
    'worker-verification',
    false,
    5242880,
    array['image/jpeg']::text[]
  ),
  (
    'worker-profile-photos',
    'worker-profile-photos',
    true,
    5242880,
    array['image/jpeg']::text[]
  )
on conflict (id) do update
set
  name = excluded.name,
  public = excluded.public,
  file_size_limit = excluded.file_size_limit,
  allowed_mime_types = excluded.allowed_mime_types;