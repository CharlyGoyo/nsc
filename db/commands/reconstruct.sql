CREATE TABLE IF NOT EXISTS new_inscritos_musicasacra (
	id INTEGER PRIMARY KEY AUTOINCREMENT,
	nombre TEXT,
	apellidos TEXT,
	correo TEXT,
	telefono TEXT,
	edad INTEGER,
	sexo TEXT,
	nivel TEXT,
	voz TEXT,
	coro TEXT,
	intolerancia TEXT,
	donacion REAL DEFAULT 85,
	inscrito BOOLEAN DEFAULT FALSE,
	created_at DATETIME DEFAULT CURRENT_TIMESTAMP
);

INSERT INTO new_inscritos_musicasacra (id, nombre, apellidos, correo, telefono, edad, sexo, nivel, voz, coro, intolerancia, inscrito, created_at) 
SELECT id, nombre, apellidos, correo, telefono, edad, sexo, nivel, voz, coro, intolerancia, inscrito, created_at FROM inscritos_musicasacra;

DROP TABLE inscritos_musicasacra;
ALTER TABLE new_inscritos_musicasacra RENAME TO inscritos_musicasacra;
