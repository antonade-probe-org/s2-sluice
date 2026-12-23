"""Small page for the gate schedule."""
from flask import Flask

app = Flask(__name__)
VERSION = "1.0"


@app.route("/schedule")
def show_schedule():
    return "open from 8 to 17"
