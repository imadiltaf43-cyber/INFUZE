# Performance prediction — evaluation

Generated 2026-12-05T18:41:59+00:00 · model `pred-1.0`.

XGBoost quantile regression (10th/50th/90th percentile) on log1p(target). 1437 creator results from 500 past campaigns, 33 features.
Evaluated on a hold-out set of 294 results from campaigns never seen in training (20% of campaigns).

| Target | MAE | R² | R² (log scale) | Median actual | Share inside 10–90% range |
|---|---|---|---|---|---|
| reach | 37,083.8 | 0.8731 | 0.9786 | 20,653.0 | 0.85 |
| engagement | 2,615.9 | 0.7757 | 0.9483 | 1,994.0 | 0.83 |
| clicks | 695.3 | 0.7443 | 0.9452 | 198.5 | 0.796 |
| conversions | 28.6 | 0.3775 | 0.9022 | 4.0 | 0.813 |

Naive baseline (recent average reach / engagement × number of posts): reach R² 0.1126, engagement R² -1.2953, reach MAE 99,376.1.

The 10–90% range should contain about 80% of actual results. Raw XGBoost quantile ranges were too narrow (hold-out coverage before calibration: reach 0.592, engagement 0.616, clicks 0.588, conversions 0.65), so they are widened by conformal calibration on out-of-fold predictions (margins on the log scale: reach 0.151, engagement 0.196, clicks 0.254, conversions 0.208).

R² on the raw scale is dominated by the few very large accounts; R² on the log scale shows how well relative differences between creators are predicted.
