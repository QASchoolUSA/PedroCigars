-- Lifetime smoked stick count per inventory row (local mirror of smokedCount).
alter table public.inventory_items
  add column if not exists smoked_count int not null default 0;
