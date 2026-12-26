"""Local policy for the operator tools. Never evaluated as shell input."""
from pathlib import Path
import math
import yaml

ROOT = Path(__file__).resolve().parents[1]


def settings(path=ROOT / "config/settings.yaml"):
    data = yaml.safe_load(path.read_text())
    bounds = {"version": 1, "timeout_minutes": 180, "max_review_rounds": 5,
              "max_repair_attempts": 5}
    if not isinstance(data, dict) or set(data) != set(bounds) | {"budget_usd"}:
        raise ValueError("Unknown or missing attitude")
    for key, limit in bounds.items():
        if type(data[key]) is not int or not 1 <= data[key] <= limit:
            raise ValueError(f"{key} must be between 1 and {limit}")
    budget = data["budget_usd"]
    if budget is not None and (type(budget) not in (int, float)
                               or not math.isfinite(budget) or budget <= 0):
        raise ValueError("Invalid planning budget")
    return data


if __name__ == "__main__":
    print(settings())
