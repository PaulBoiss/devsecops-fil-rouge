import os
import sqlite3

import yaml
from flask import Flask, abort, jsonify, request

app = Flask(__name__)
# Secrets lus dans l'environnement (TP 1) : jamais dans le code
app.config["SECRET_KEY"] = os.environ.get("SECRET_KEY") or os.urandom(32)

PAYMENT_API_KEY = os.environ.get("PAYMENT_API_KEY")
DB = os.environ.get("DB_PATH", "/tmp/cantine.db")
JOURS = {"lundi", "mardi", "mercredi", "jeudi", "vendredi"}


def init_db():
    with sqlite3.connect(DB) as conn:
        conn.execute("CREATE TABLE IF NOT EXISTS menus (day TEXT, name TEXT, price REAL)")
        if conn.execute("SELECT COUNT(*) FROM menus").fetchone()[0] == 0:
            conn.execute("INSERT INTO menus VALUES ('lundi', 'Lasagnes', 4.5)")


init_db()


@app.route("/health")
def health():
    return {"status": "ok"}


@app.route("/menus")
def menus():
    day = request.args.get("day", "lundi")
    if day not in JOURS:
        abort(400)
    # Requête paramétrée (TP 2) : la valeur n'est jamais interprétée comme du SQL
    with sqlite3.connect(DB) as conn:
        rows = conn.execute(
            "SELECT name, price FROM menus WHERE day = ?", (day,)
        ).fetchall()
    return jsonify(rows)


# Route /ping supprimée (TP 2) : aucune utilité métier, et une injection de commande


@app.route("/import", methods=["POST"])
def import_menus():
    data = yaml.safe_load(request.data)
    if not isinstance(data, list):
        abort(400)
    return {"imported": len(data)}


if __name__ == "__main__":
    # Lancement local seulement : en conteneur, c'est gunicorn qui sert l'application (TP 5)
    app.run(host="127.0.0.1", port=5000)
