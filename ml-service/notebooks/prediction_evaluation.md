# Performance prediction — evaluation

Generated 2026-12-05T17:23:18+00:00 · model `pred-1.0`.

XGBoost quantile regression (10th/50th/90th percentile) on log1p(target). 1437 creator results from 500 past campaigns, 33 features.
Evaluated on a hold-out set of 288 results from campaigns never seen in training (20% of campaigns).

| Target | MAE | R² | R² (log scale) | Median actual | Share inside 10–90% range |
|---|---|---|---|---|---|
| reach | 35,380.9 | 0.892 | 0.9781 | 25,906.0 | 0.826 |
| engagement | 2,704.8 | 0.7476 | 0.9567 | 2,316.5 | 0.892 |
| clicks | 823.8 | 0.688 | 0.9443 | 268.0 | 0.854 |
| conversions | 47.4 | 0.3676 | 0.8773 | 4.0 | 0.792 |

Naive baseline (recent average reach / engagement × number of posts): reach R² 0.3329, engagement R² -0.1467, reach MAE 88,675.9.

The 10–90% range should contain about 80% of actual results. Raw XGBoost quantile ranges were too narrow (hold-out coverage before calibration: reach 0.618, engagement 0.618, clicks 0.615, conversions 0.556), so they are widened by conformal calibration on out-of-fold predictions (margins on the log scale: reach 0.146, engagement 0.201, clicks 0.252, conversions 0.215).

R² on the raw scale is dominated by the few very large accounts; R² on the log scale shows how well relative differences between creators are predicted.
