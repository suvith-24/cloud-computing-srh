-- One row per SHP05 (Vertex Auto Parts) booking, October 2026: the data source for the dashboard.
SELECT
  b.shipment_id, b.booking_date, b.mode, b.trade_lane,
  CONCAT(b.origin, '→', b.destination) AS lane,
  b.carrier_code,
  COALESCE(b.equipment, b.weight_break) AS unit_type,
  b.quantity, b.unit, b.unit_rate_usd, b.total_cost_usd,
  sp.cheapest_spot_usd,
  ROUND((b.unit_rate_usd - sp.cheapest_spot_usd) * b.quantity, 2) AS overpay_vs_cheapest_spot_usd,
  lt.rate_usd AS carrier_long_term_usd,
  ROUND((b.unit_rate_usd - lt.rate_usd) * b.quantity, 2) AS spot_minus_long_term_usd,
  DATETIME_DIFF(s.actual_arrival, s.planned_arrival, HOUR) AS delay_hours,
  CASE WHEN s.schedule_id IS NULL THEN NULL
       WHEN DATETIME_DIFF(s.actual_arrival, s.planned_arrival, HOUR) <= 24 THEN 1 ELSE 0 END AS on_time_24h
FROM freight.bookings AS b
LEFT JOIN (
  SELECT rate_date, origin, destination,
         IFNULL(equipment, '') AS eq, IFNULL(weight_break, '') AS wb,
         MIN(rate_usd) AS cheapest_spot_usd
  FROM freight.rates
  WHERE contract_type = 'spot' AND rate_date BETWEEN '2026-10-01' AND '2026-10-31'
  GROUP BY 1, 2, 3, 4, 5
) AS sp
  ON  sp.rate_date = b.booking_date AND sp.origin = b.origin AND sp.destination = b.destination
  AND sp.eq = IFNULL(b.equipment, '') AND sp.wb = IFNULL(b.weight_break, '')
LEFT JOIN freight.rates AS lt
  ON  lt.contract_type = 'long_term' AND lt.rate_date = b.booking_date
  AND lt.origin = b.origin AND lt.destination = b.destination AND lt.carrier_code = b.carrier_code
  AND IFNULL(lt.equipment, '') = IFNULL(b.equipment, '')
  AND IFNULL(lt.weight_break, '') = IFNULL(b.weight_break, '')
LEFT JOIN freight.schedules AS s ON s.schedule_id = b.schedule_id
WHERE b.shipper_id = 'SHP05'
  AND b.booking_date BETWEEN '2026-10-01' AND '2026-10-31'
