ALTER TABLE public.expiration_records
    ADD COLUMN photo_webp_base64 text
    CHECK (char_length(photo_webp_base64) <= 163840);
