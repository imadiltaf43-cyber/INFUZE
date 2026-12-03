# Creator Intelligence — evaluation

Generated 2026-12-03T16:55:44+00:00 · model `intel-1.0` · 320 creators, 16 planted fakes.

## Segmentation (K-Means)

K-Means on standardised [log followers, 6-month growth, engagement vs the expected level for the account size], fitted on creators not flagged HIGH risk (302 of 320).

| k | silhouette |
|---|---|
| 2 | 0.3691 |
| 3 | 0.2976 |
| 4 | 0.3277 |
| 5 | 0.3167 |
| 6 | 0.3082 |
| 7 | 0.3081 |
| 8 | 0.3071 |

Chosen **k = 4** (best silhouette in 3–6, 0.3277).

| Segment | Creators | Median followers | Median 6-month growth | Median engagement | Generated as 'rising' |
|---|---|---|---|---|---|
| Emerging Creator | 92 | 20,426 | 2.6% | 2.94% | 4% |
| Engaged Niche Creator | 86 | 57,280 | 3.1% | 4.92% | 7% |
| Established Star | 81 | 747,785 | 3.3% | 1.76% | 9% |
| Rising Creator | 61 | 75,542 | 47.0% | 3.2% | 80% |

The last column uses the generator's hidden trajectory label as a sanity check: the 'Rising Creator' segment should be made almost entirely of creators generated as rising.

## Anomaly detection on planted fakes

Isolation Forest (300 trees) + rule signals. ROC-AUC of the Isolation Forest score alone: **0.9998**.

| Method | Flagged | Precision | Recall | F1 |
|---|---|---|---|---|
| Isolation Forest alone (top 5% anomaly score) | 17 | 0.941 | 1.0 | 0.97 |
| Rules alone (2+ risk signals) | 15 | 1.0 | 0.938 | 0.968 |
| Combined risk level = HIGH | 18 | 0.889 | 1.0 | 0.941 |
| Combined risk level = HIGH or MEDIUM | 49 | 0.327 | 1.0 | 0.492 |

Planted pattern → creators flagged HIGH:

- follower_spike: 13 / 13
- like_inflation: 15 / 15
- low_reach: 12 / 12
- foreign_audience: 16 / 16

Risk levels: {'LOW': 271, 'MEDIUM': 31, 'HIGH': 18}.

Median overall score — genuine: 57.0, planted fakes: 12.1.

Caveat: the fakes are planted by db/seed.py with clear patterns (2+ of: follower spike, bought likes, low reach, foreign audience), so near-perfect detection here shows the pipeline works end to end; real-world fake accounts are subtler and would score lower.
