-- Simple place label for humidors (Home, Office, Garage, …)
alter table public.humidors
  add column if not exists location_label text not null default '';
