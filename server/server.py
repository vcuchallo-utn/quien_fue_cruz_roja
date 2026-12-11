import sqlite3
import os

def crear_db():
    AQUI = os.path.dirname(os.path.abspath(__file__))   # carpeta "servidor"
    CARPETA_PROYECTO = os.path.dirname(AQUI)             # donde están los respuestas_X.txt
    RUTA_DB = os.path.join(AQUI, "votos.db")

    conexion = sqlite3.connect('votos.db', check_same_thread=False)

    conexion.execute("""
        CREATE TABLE IF NOT EXISTS votos (
            pregunta INTEGER NOT NULL,
            opcion INTEGER NOT NULL,
            total INTEGER NOT NULL DEFAULT 0,
            PRIMARY KEY (pregunta, opcion)
        )
    """)

    conexion.execute(""" 
        CREATE TABLE IF NOT EXISTS registro (
            id TEXT PRIMARY KEY,
            pregunta INTEGER NOT NULL,
            opcion INTEGER NOT NULL,
            tablet TEXT NOT NULL,
            momento REAL NOT NULL
        )
    """)

    for pregunta in range(10):
            for opcion in range(4):
                conexion.execute(
                    "INSERT OR IGNORE INTO votos (pregunta, opcion) VALUES (?, ?)", 
                    (pregunta, opcion)
                )
    conexion.commit()
    return conexion

if __name__ == "__main__":
    db = crear_db()
    for fila in db.execute("SELECT * FROM votos ORDER BY pregunta, opcion LIMIT 8"):
        print(fila)