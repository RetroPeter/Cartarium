-- Der Schutz des ganzen Buchs entfällt: Es gelten nur noch die Schlösser an den Angaben.
-- Bücher, die bisher als Ganzes geschützt waren, bekommen dabei keine Schlösser.
ALTER TABLE books DROP COLUMN locked;
