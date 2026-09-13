-- Servly private Customer booking-photo storage.
-- Direct client Storage access is intentionally not granted.
-- Upload/read operations are mediated by authenticated Edge Functions.

insert into storage.buckets (
  id,
  name,
  public,
  file_size_limit,
  allowed_mime_types
)
values (
  'booking-photos',
  'booking-photos',
  false,
  5242880,
  array['image/jpeg']::text[]
)
on conflict (id) do update
set
  public = false,
  file_size_limit = excluded.file_size_limit,
  allowed_mime_types = excluded.allowed_mime_types;