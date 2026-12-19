CREATE TABLE IF NOT EXISTS users (
  id          TEXT PRIMARY KEY,          -- معرّف حساب Google (sub)
  email       TEXT NOT NULL,
  name        TEXT,
  picture     TEXT,
  created_at  INTEGER NOT NULL,          -- ms
  last_login  INTEGER NOT NULL,          -- ms
  login_count INTEGER NOT NULL DEFAULT 1,
  app_version TEXT,
  platform    TEXT,
  lang        TEXT
);
CREATE INDEX IF NOT EXISTS idx_users_email ON users(email);
CREATE INDEX IF NOT EXISTS idx_users_last_login ON users(last_login);
