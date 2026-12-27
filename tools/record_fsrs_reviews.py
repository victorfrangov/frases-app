#!/usr/bin/env python3
"""Record reviews from py-fsrs, the reference scheduler, for FSRSTests to replay.

    pip install fsrs==6.3.4 && python3 tools/record_fsrs_reviews.py
"""
import json
import random
from datetime import datetime, timedelta, timezone
from pathlib import Path

from fsrs import Card, Rating, Scheduler

OUTPUT = Path(__file__).resolve().parent.parent / "Core/Tests/FrasesCoreTests/Fixtures/fsrs_reviews.json"
random.seed(9263)
histories = []
for n in range(400):
    retention = random.choice([0.8, 0.85, 0.9, 0.95])
    scheduler = Scheduler(desired_retention=retention, enable_fuzzing=False)
    card, now, reviews = Card(), datetime(2027, 1, 1, 8, tzinfo=timezone.utc), []
    for _ in range(12):
        rating = random.choices(list(Rating), weights=[2, 1, 5, 1])[0]
        card, _log = scheduler.review_card(card, rating, now)
        reviews.append({
            "at": now.timestamp(), "rating": int(rating), "phase": int(card.state), "step": card.step or 0,
            "stability": card.stability, "difficulty": card.difficulty,
            "wait": (card.due - now).total_seconds(),
        })
        # Sometimes on time, sometimes late, sometimes again the same day.
        gap = random.choice(["due", "due", "late", "same day"])
        if gap == "same day" or (gap == "due" and card.due - now < timedelta(days=1)):
            now += timedelta(minutes=10)
        else:
            now += timedelta(days=max(1, (card.due - now).days) + (random.randint(1, 40) if gap == "late" else 0))
    histories.append({"retention": retention, "reviews": reviews})
OUTPUT.write_text(json.dumps(histories))
print(sum(len(h["reviews"]) for h in histories), "reviews ->", OUTPUT.name, f"{OUTPUT.stat().st_size // 1024} KB")
