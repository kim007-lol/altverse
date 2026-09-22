-- Koleksi seri milik reader (mirip "playlist"). Satu reader punya banyak koleksi;
-- tiap koleksi berisi banyak seri lewat tabel penghubung soc_collection_series.
CREATE TABLE soc_collections (
    id          BIGSERIAL PRIMARY KEY,
    user_id     BIGINT NOT NULL REFERENCES usr_users(id) ON DELETE CASCADE,
    name        VARCHAR(255) NOT NULL,
    description TEXT,
    created_at  TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW(),
    updated_at  TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_soc_collections_user_id ON soc_collections (user_id);

-- Relasi many-to-many koleksi ↔ seri. PK gabungan mencegah duplikat seri.
CREATE TABLE soc_collection_series (
    collection_id BIGINT NOT NULL REFERENCES soc_collections(id) ON DELETE CASCADE,
    series_id     BIGINT NOT NULL REFERENCES cnt_series(id)      ON DELETE CASCADE,
    created_at    TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW(),
    PRIMARY KEY (collection_id, series_id)
);

CREATE INDEX idx_soc_collection_series_series_id ON soc_collection_series (series_id);
