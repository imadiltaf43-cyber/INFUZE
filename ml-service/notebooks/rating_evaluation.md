# Post-campaign performance rating — sanity check

Generated 2026-12-07T18:34:28+00:00. 1437 past creator results rated, 309 creators with a long-term score.

Each result is compared with the model's out-of-fold prediction (made without seeing that campaign) plus the delivery record. Formula: see ml-service/app/rating.py.

| Classification | Share |
|---|---|
| Excellent | 26.2% |
| Good | 44.3% |
| Average | 27.5% |
| Poor | 2.1% |

| Versus prediction | Share |
|---|---|
| ABOVE | 15.0% |
| ON | 78.1% |
| BELOW | 6.9% |

Because the 10–90% ranges are calibrated, about 80% of results should be ON and about 10% each ABOVE / BELOW.

Median long-term score: genuine creators 74.2 (n=293), planted fakes 67.3 (n=16).
