-- Liliane kann im Dashboard einen privaten Eintrag zur gleichen Zeit wie
-- einen Kundentermin (oder eine Sperrzeit) erfassen. Die Überschneidungs-
-- Sperre gilt daher nur noch zwischen Kundenterminen. Online-Buchungen
-- bleiben geschützt: book_appointment() und get_unavailable_slots() prüfen
-- weiterhin alle gebuchten Einträge, private eingeschlossen.
alter table public.appointments drop constraint if exists appointments_no_overlap;
alter table public.appointments
  add constraint appointments_no_overlap
  exclude using gist (
    tstzrange(starts_at, ends_at, '[)') with &&
  ) where (status = 'booked' and not is_private);

create or replace function public.prevent_cross_calendar_overlap()
returns trigger
language plpgsql
security definer set search_path = public
as $$
begin
  if tg_table_name = 'appointments' then
    if new.status = 'booked' and not new.is_private and exists (
      select 1 from public.blocked_times b
      where tstzrange(b.starts_at, b.ends_at, '[)') && tstzrange(new.starts_at, new.ends_at, '[)')
    ) then
      raise exception 'Der Zeitraum wurde im Kalender gesperrt.';
    end if;
  elsif tg_table_name = 'blocked_times' then
    if exists (
      select 1 from public.appointments a
      where a.status = 'booked' and not a.is_private
        and tstzrange(a.starts_at, a.ends_at, '[)') && tstzrange(new.starts_at, new.ends_at, '[)')
    ) then
      raise exception 'In diesem Zeitraum besteht bereits ein Termin.';
    end if;
  end if;
  return new;
end;
$$;
