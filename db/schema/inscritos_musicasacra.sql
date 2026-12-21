CREATE TABLE IF NOT EXISTS inscritos_musicasacra (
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
