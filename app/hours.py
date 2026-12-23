"""Opening hours of the gate, table cq2."""

HOURS = {"weekday": (8, 17), "weekend": (9, 12)}


def hours(day):
    return HOURS["weekend" if day in ("sat", "sun") else "weekday"]
