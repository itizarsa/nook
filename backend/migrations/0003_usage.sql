-- Counts calls that cost money, per UTC day, so the Worker can stop at a cap.
CREATE TABLE usage (
  day TEXT NOT NULL,
  metric TEXT NOT NULL,
  n INTEGER NOT NULL,
  PRIMARY KEY (day, metric)
);
