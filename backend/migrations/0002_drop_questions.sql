-- Agent questions were dropped: soft-delete any question rows and give them a new seq so clients drop them on the next pull.
UPDATE seq SET n = n + 1;
UPDATE items
SET deletedAt = strftime('%s', 'now') * 1000,
    updatedAt = max(updatedAt + 1, strftime('%s', 'now') * 1000),
    seq = (SELECT n FROM seq)
WHERE kind = 'question' AND deletedAt IS NULL;
