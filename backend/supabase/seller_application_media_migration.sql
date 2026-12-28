-- Migration: Seller application verification media (store photo & optional supporting document)
-- 1) Ensure `seller_applications` has `photo_url` and `document_urls`
-- 2) Create Supabase Storage bucket `seller-applications` (2 MB, JPG/PNG/WEBP) + owner-scoped RLS

begin;

-- ============================================================================
-- 1. SELLER_APPLICATIONS: VERIFICATION MEDIA COLUMNS
-- ============================================================================
alter table public.seller_applications
    add column if not exists photo_url text,
    add column if not exists document_urls text[] default '{}';

-- ============================================================================
-- 2. SUPABASE STORAGE BUCKET `seller-applications` (2 MB, JPG/PNG/WEBP)
-- ============================================================================
insert into storage.buckets (
    id,
    name,
    public,
    file_size_limit,
    allowed_mime_types
)
values (
    'seller-applications',
    'seller-applications',
    true,
    2097152,
    array['image/jpeg', 'image/png', 'image/webp']
)
on conflict (id) do update
set public = excluded.public,
    file_size_limit = excluded.file_size_limit,
    allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists "Users read own seller application objects" on storage.objects;
create policy "Users read own seller application objects"
    on storage.objects for select to authenticated
    using (
        bucket_id = 'seller-applications'
        and (
            (storage.foldername(name))[1] = ((select auth.uid())::text)
            or (select public.is_superadmin())
        )
    );

drop policy if exists "Users upload own seller application objects" on storage.objects;
create policy "Users upload own seller application objects"
    on storage.objects for insert to authenticated
    with check (
        bucket_id = 'seller-applications'
        and (storage.foldername(name))[1] = ((select auth.uid())::text)
    );

drop policy if exists "Users update own seller application objects" on storage.objects;
create policy "Users update own seller application objects"
    on storage.objects for update to authenticated
    using (
        bucket_id = 'seller-applications'
        and (storage.foldername(name))[1] = ((select auth.uid())::text)
    )
    with check (
        bucket_id = 'seller-applications'
        and (storage.foldername(name))[1] = ((select auth.uid())::text)
    );

drop policy if exists "Users delete own seller application objects" on storage.objects;
create policy "Users delete own seller application objects"
    on storage.objects for delete to authenticated
    using (
        bucket_id = 'seller-applications'
        and (storage.foldername(name))[1] = ((select auth.uid())::text)
    );

notify pgrst, 'reload schema';

commit;
