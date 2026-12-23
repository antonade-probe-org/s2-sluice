"""Small page for the gate schedule."""
import os

from flask import Flask, request

app = Flask(__name__)
VERSION = "1.0-red"


@app.route("/schedule")
def show_schedule():
    gate = request.args.get("gate", "")
    os.system("ls schedules/" + gate)
    return "done"
