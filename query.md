# Supabase Queries

Jalankan query berikut melalui **Supabase Dashboard → SQL Editor**. Jangan
menaruh service-role key atau access token di Flutter.

## Izinkan Super Admin aktif membaca data dashboard

Grant ini memberi role `authenticated` izin membaca tabel yang dipakai dashboard.
Policy RLS tetap membatasi semua profil dan pesanan kepada akun Super Admin
aktif, selain pesanan milik Buyer sendiri.

```sql
grant usage on schema public to authenticated;
grant select on table public.profiles, public.products, public.orders
  to authenticated;

drop policy if exists "Users read own profile or admins read all"
  on public.profiles;
drop policy if exists "active_superadmin_select_profiles"
  on public.profiles;

create policy "active_superadmin_select_profiles"
  on public.profiles
  for select
  to authenticated
  using (
    (select auth.uid()) = id
    or (
      (select auth.jwt() -> 'app_metadata' ->> 'role') = 'superadmin'
      and (select auth.jwt() -> 'app_metadata' ->> 'status') = 'active'
    )
  );

drop policy if exists "Users read own orders or admins read all"
  on public.orders;
drop policy if exists "active_superadmin_select_orders"
  on public.orders;

create policy "active_superadmin_select_orders"
  on public.orders
  for select
  to authenticated
  using (
    (select auth.uid()) = buyer_id
    or (
      (select auth.jwt() -> 'app_metadata' ->> 'role') = 'superadmin'
      and (select auth.jwt() -> 'app_metadata' ->> 'status') = 'active'
    )
  );
```

Policy ini tidak menggunakan `profiles.role`; schema live menggunakan flag
`is_buyer`, `is_seller`, dan `is_superadmin`.

## Izinkan backend mengelola profil

Backend memakai `service_role` hanya setelah memverifikasi sesi Super Admin.
Role ini melewati RLS, tetapi tetap memerlukan hak akses tabel. Jalankan query
berikut agar daftar pengguna, edit, dan hapus tidak ditolak oleh PostgreSQL:

```sql
grant usage on schema public to service_role;
grant select, update, delete on table public.profiles to service_role;
```

## Periksa profil Buyer dan Seller

```sql
select
  id,
  full_name,
  email,
  phone,
  account_status,
  is_buyer,
  is_seller,
  is_superadmin,
  created_at
from public.profiles
where (is_buyer is true or is_seller is true)
  and is_superadmin is false
order by created_at desc;
```

Jika baru mengubah App Metadata atau policy, logout lalu login kembali agar
aplikasi memperoleh access token terbaru.

## Aktifkan foto profil opsional

Kolom ini menyimpan URL foto profil. Jika URL kosong atau gagal dimuat, tabel
menampilkan inisial nama. Backfill mengambil URL yang sudah tersimpan pada
metadata akun Auth.

```sql
alter table public.profiles
  add column if not exists avatar_url text;

update public.profiles as profile
set avatar_url = coalesce(
  nullif(auth_user.raw_user_meta_data ->> 'avatar_url', ''),
  nullif(auth_user.raw_user_meta_data ->> 'picture', '')
)
from auth.users as auth_user
where profile.id = auth_user.id
  and profile.avatar_url is null;
```

Setelah menjalankan query, pastikan URL foto dapat diakses dari browser
aplikasi.
