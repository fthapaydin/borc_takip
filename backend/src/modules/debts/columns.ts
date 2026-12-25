/** Gün Türkiye saatine göre döner (VAD-1). */
export const TODAY = `(now() at time zone 'Europe/Istanbul')::date`;

export const DEBT_COLUMNS = `id, contact_id as "contactId", contact_name as "contactName", contact_phone as "contactPhone",
  direction, unit, amount, paid, remaining, issue_date as "issueDate", due_date as "dueDate", description,
  cancelled_at as "cancelledAt", cancel_reason as "cancelReason",
  case when cancelled_at is not null then 'cancelled' when remaining = 0 then 'paid'
       when due_date < ${TODAY} then 'overdue' when due_date = ${TODAY} then 'today' else 'open' end as status`;
