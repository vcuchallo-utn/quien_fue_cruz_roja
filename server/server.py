import sqlite3
import os
import json
import time
import threading
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

db = None
candado = threading.Lock()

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
            duracion_voto REAL NOT NULL,
            momento TEXT DEFAULT (datetime('now', 'localtime'))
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

def registrar_voto(id_voto, pregunta, opcion, tablet, duracion_voto):
    """Devuelve True si el voto es nuevo, False si ya estaba (se repite)"""
    with candado:
        try:
            db.execute(
                "INSERT INTO registro (id, pregunta, opcion, tablet, duracion_voto) VALUES (?,?,?,?,?)", 
                (id_voto, pregunta, opcion, tablet, duracion_voto)
            )
        except sqlite3.IntegrityError:
            db.rollback()
            return False
        db.execute(
            "UPDATE votos SET total = total + 1 WHERE pregunta = ? AND opcion = ?",
            (pregunta, opcion)
        )
        db.commit()
        return True

def leer_resultados():
    resultados = [[0] * 4 for _ in range(10)]  # 10 preguntas, 4 opciones cada una
    with candado:
        filas = db.execute("SELECT pregunta, opcion, total FROM votos").fetchall()
    for p,o,v in filas:
        resultados[p][o] = v
    return {"resultados": resultados}

def error(mensaje): return {"error": mensaje}

class Manejador(BaseHTTPRequestHandler):

    ## Secuencia de instrucciones que hace para acceder a la tabla de las respuestas
    def responder(self, codigo, datos): 
        cuerpo = json.dumps(datos).encode("utf-8")
        self.send_response(codigo)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(cuerpo)))
        self.end_headers()
        self.wfile.write(cuerpo)

    ## Esto es lo que ejecuta cada vez que se hacen solicitudes estilo GET
    def do_GET(self): 
        if self.path == "/resultados":
            self.responder(200, leer_resultados())
        else:
            self.responder(404, error("no existe"))

    def do_POST(self):
        if self.path != "/votar":
            self.responder(404, error("no existe"))
            return
        try:
            largo = int(self.headers["Content-Length"])
            cuerpo = self.rfile.read(largo)
            datos = json.loads(cuerpo)

            id_voto = str(datos["id"])
            pregunta = int(datos["pregunta"])
            opcion = int(datos["opcion"])
            tablet = str(datos.get("tablet", ""))
            duracion_voto = float(datos.get("duracion_voto", 0))
        except(ValueError, KeyError, TypeError):
            self.responder(400, error("datos invalidos"))
            return
        if not(0 <= pregunta < 10 and 0 <= opcion < 4):
            self.responder(400, error("pregunta u opcion fuera de rango"))
            return

        nuevo = registrar_voto(id_voto,pregunta,opcion,tablet,duracion_voto)
        respuesta = leer_resultados()
        respuesta["duplicado"] = not nuevo
        self.responder(200, respuesta)

if __name__ == "__main__":
    db = crear_db()
    servidor = ThreadingHTTPServer(("0.0.0.0", 5000), Manejador)
    print("Servidor escuchando en el puerto 5000. Ctrl+C para detener.")
    servidor.serve_forever()