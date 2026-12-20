-- Humidor core schema

create extension if not exists "pgcrypto";

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  display_name text not null,
  avatar_url text,
  leaderboard_opt_in boolean not null default false,
  show_anonymized_rank boolean not null default true,
  city text,
  created_at timestamptz not null default now()
);

create table if not exists public.cigars (
  id uuid primary key default gen_random_uuid(),
  brand text not null,
  line text not null,
  vitola text not null,
  length_inches numeric,
  ring_gauge int,
  wrapper text,
  country text,
  strength text,
  image_url text,
  search_text text generated always as (
    lower(coalesce(brand,'') || ' ' || coalesce(line,'') || ' ' || coalesce(vitola,'') || ' ' || coalesce(wrapper,'') || ' ' || coalesce(country,''))
  ) stored,
  created_at timestamptz not null default now()
);

create table if not exists public.barcodes (
  upc text primary key,
  cigar_id uuid not null references public.cigars(id) on delete cascade,
  product_label text
);

create table if not exists public.aliases (
  id uuid primary key default gen_random_uuid(),
  raw_text text not null,
  cigar_id uuid not null references public.cigars(id) on delete cascade,
  created_by uuid references auth.users(id),
  created_at timestamptz not null default now()
);

create unique index if not exists aliases_raw_text_idx on public.aliases (lower(raw_text));

create table if not exists public.market_prices (
  id uuid primary key default gen_random_uuid(),
  cigar_id uuid not null references public.cigars(id) on delete cascade,
  price_cents int not null,
  source text not null,
  confidence numeric not null default 0.7,
  observed_at timestamptz not null default now()
);

create index if not exists market_prices_cigar_observed_idx
  on public.market_prices (cigar_id, observed_at desc);

create table if not exists public.humidors (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  name text not null,
  type text not null default 'desktop',
  capacity int not null default 50,
  target_rh numeric not null default 69,
  notes text not null default '',
  updated_at timestamptz not null default now()
);

create table if not exists public.inventory_items (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  humidor_id uuid not null references public.humidors(id) on delete cascade,
  cigar_id uuid not null,
  brand text not null,
  line text not null,
  vitola text not null,
  quantity int not null default 1,
  purchase_price_cents int,
  override_price_cents int,
  notes text not null default '',
  capture_method text not null default 'manual',
  date_added timestamptz not null default now()
);

create table if not exists public.leaderboard_snapshots (
  user_id uuid primary key references auth.users(id) on delete cascade,
  display_name text not null,
  total_value_cents int not null default 0,
  stick_count int not null default 0,
  is_anonymous boolean not null default false,
  updated_at timestamptz not null default now()
);

-- RLS
alter table public.profiles enable row level security;
alter table public.humidors enable row level security;
alter table public.inventory_items enable row level security;
alter table public.leaderboard_snapshots enable row level security;
alter table public.aliases enable row level security;
alter table public.cigars enable row level security;
alter table public.barcodes enable row level security;
alter table public.market_prices enable row level security;

create policy "Profiles are readable by owner"
  on public.profiles for select using (auth.uid() = id);

create policy "Profiles upsert by owner"
  on public.profiles for all using (auth.uid() = id) with check (auth.uid() = id);

create policy "Humidors owner access"
  on public.humidors for all using (auth.uid() = user_id) with check (auth.uid() = user_id);

create policy "Inventory owner access"
  on public.inventory_items for all using (auth.uid() = user_id) with check (auth.uid() = user_id);

create policy "Leaderboard readable when opted in rows"
  on public.leaderboard_snapshots for select using (true);

create policy "Leaderboard upsert by owner"
  on public.leaderboard_snapshots for all using (auth.uid() = user_id) with check (auth.uid() = user_id);

create policy "Catalog read"
  on public.cigars for select using (true);

create policy "Barcodes read"
  on public.barcodes for select using (true);

create policy "Prices read"
  on public.market_prices for select using (true);

create policy "Aliases read"
  on public.aliases for select using (true);

create policy "Aliases insert authenticated"
  on public.aliases for insert with check (auth.uid() = created_by);
