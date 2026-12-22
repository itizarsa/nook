-- One counter orders every write; rows carry the value of the write that last touched them.
CREATE TABLE seq (id INTEGER PRIMARY KEY CHECK (id = 1), n INTEGER NOT NULL);
INSERT INTO seq (id, n) VALUES (1, 0);

CREATE TABLE items (
  id TEXT PRIMARY KEY,
  kind TEXT NOT NULL,
  title TEXT NOT NULL,
  body TEXT NOT NULL,
  meta TEXT NOT NULL,
  quadrant TEXT,
  doneAt INTEGER,
  inboxAt INTEGER,
  createdAt INTEGER NOT NULL,
  updatedAt INTEGER NOT NULL,
  deletedAt INTEGER,
  seq INTEGER NOT NULL
);
CREATE INDEX items_seq ON items (seq);
CREATE INDEX items_inbox ON items (inboxAt) WHERE inboxAt IS NOT NULL AND deletedAt IS NULL;

CREATE TABLE blocks (
  id TEXT PRIMARY KEY,
  date TEXT NOT NULL,
  startMin INTEGER NOT NULL,
  endMin INTEGER NOT NULL,
  itemId TEXT,
  title TEXT NOT NULL,
  updatedAt INTEGER NOT NULL,
  deletedAt INTEGER,
  seq INTEGER NOT NULL
);
CREATE INDEX blocks_seq ON blocks (seq);

CREATE TABLE links (
  fromId TEXT NOT NULL,
  toId TEXT NOT NULL,
  createdAt INTEGER NOT NULL,
  PRIMARY KEY (fromId, toId)
);
CREATE INDEX links_to ON links (toId);
