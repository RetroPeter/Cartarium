-- Der automatische Abgleich kennt seit 1.6.6 mehr Felder. In neuen Einstellungen sind sie
-- angehakt; hier kommen sie einmal zu den schon gespeicherten dazu. Was eine Bibliothek
-- sonst gewählt hat, bleibt, und abwählen lassen sie sich danach wie jedes andere Feld.
UPDATE auto_match_settings
SET config = json_set(config, '$.fields', json((
    SELECT json_group_array(value) FROM (
        SELECT value FROM json_each(auto_match_settings.config, '$.fields')
        UNION ALL
        SELECT column1 FROM (VALUES ('subtitle'), ('edition'), ('abridgement'), ('arcs'),
                                    ('credits'), ('page_count'), ('duration'))
        WHERE column1 NOT IN (SELECT value FROM json_each(auto_match_settings.config, '$.fields'))
    )
)))
WHERE json_type(config, '$.fields') = 'array';
