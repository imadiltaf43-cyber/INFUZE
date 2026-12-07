"""
Trains every model from the generated dataset in ml-service/data/ and writes:
  models/intelligence.joblib, models/prediction.joblib
  data/past_predictions.csv   out-of-fold predictions for every past campaign result (what the
                              model would have predicted before that campaign); the Node script
                              `npm run analyze-all` turns them into performance ratings
  notebooks/intelligence_evaluation.{md,json}, notebooks/prediction_evaluation.{md,json},
  notebooks/rating_evaluation.{md,json}

Run from ml-service/:   .venv/Scripts/python -m app.train
"""

from __future__ import annotations

import csv
import json
import math
from collections import defaultdict
from datetime import datetime, timezone

import joblib
import numpy as np
from sklearn.metrics import (confusion_matrix, f1_score, mean_absolute_error, precision_score,
                             r2_score, recall_score, roc_auc_score)
from sklearn.model_selection import GroupKFold, GroupShuffleSplit

from .catalog import DATA_DIR, DELIVERABLE_TYPES, MODELS_DIR, NOTEBOOKS_DIR
from .features import creator_features, recent_summary, snapshots_from_dicts
from .intelligence import IntelligenceModel
from .matching import components
from .prediction import TARGETS, PredictionModel, feature_row, to_matrix
from .rating import long_term, rate_creator

TARGET_COLUMN = {"reach": "reach", "engagement": "engagements", "clicks": "clicks",
                 "conversions": "conversions"}


def read_csv(name: str) -> list[dict]:
    with open(DATA_DIR / name, encoding="utf-8") as f:
        return list(csv.DictReader(f))


def load_dataset():
    creators = {r["creator_id"]: r for r in read_csv("creators.csv")}
    profiles = read_csv("social_profiles.csv")
    metrics = defaultdict(list)
    for m in read_csv("creator_metrics.csv"):
        metrics[m["profile_id"]].append(m)
    by_creator = defaultdict(list)
    for p in profiles:
        by_creator[p["creator_id"]].append({
            "platform": p["platform"],
            "audience": json.loads(p["audience"]),
            "snapshots": snapshots_from_dicts(metrics[p["profile_id"]]),
        })
    campaigns = read_csv("past_campaigns.csv")
    return creators, by_creator, campaigns


def campaign_from_row(r: dict) -> dict:
    return {
        "niches": [r["niche"]],
        "objective": r["objective"],
        "platform": r["platform"],
        "ageMin": int(r["age_min"]),
        "ageMax": int(r["age_max"]),
        "cities": [] if r["target_cities"] == "ALL" else r["target_cities"].split("|"),
        "budget": float(r["budget"]),
        "creatorCount": int(r["creator_count"]),
        "deliverables": {t: int(r[f"n_{t.lower()}"]) for t in DELIVERABLE_TYPES},
    }


# ------------------------------------------------------------------------ intelligence
def train_intelligence(creators, by_creator):
    ids = sorted(by_creator)
    feats = [creator_features(by_creator[i]) for i in ids]
    model = IntelligenceModel()
    model.fit(feats)
    results = {i: model.analyze(f) for i, f in zip(ids, feats)}

    y = np.array([int(creators[i]["is_fake"]) for i in ids])
    risk = np.array([results[i]["risk"]["level"] for i in ids])
    raw = np.array([results[i]["risk"]["anomalyScore"] for i in ids])
    pct = np.array([results[i]["risk"]["anomalyPercentile"] for i in ids])
    n_sig = np.array([len(results[i]["risk"]["signals"]) for i in ids])

    def metrics(pred):
        return {
            "precision": round(float(precision_score(y, pred, zero_division=0)), 3),
            "recall": round(float(recall_score(y, pred, zero_division=0)), 3),
            "f1": round(float(f1_score(y, pred, zero_division=0)), 3),
            "flagged": int(pred.sum()),
            "confusion_matrix [[TN, FP], [FN, TP]]": confusion_matrix(y, pred).tolist(),
        }

    methods = {
        "Isolation Forest alone (top 5% anomaly score)": metrics((pct >= 95).astype(int)),
        "Rules alone (2+ risk signals)": metrics((n_sig >= 2).astype(int)),
        "Combined risk level = HIGH": metrics((risk == "HIGH").astype(int)),
        "Combined risk level = HIGH or MEDIUM": metrics((risk != "LOW").astype(int)),
    }

    pattern_recall = {}
    for pattern in ("follower_spike", "like_inflation", "low_reach", "foreign_audience"):
        idx = [k for k, i in enumerate(ids) if pattern in creators[i]["fake_patterns"].split("|")]
        if idx:
            pattern_recall[pattern] = {
                "creators": len(idx),
                "flagged_high": int(sum(risk[k] == "HIGH" for k in idx)),
            }

    labels = [results[i]["segment"] for i in ids]
    segments = {}
    for name in sorted(set(labels)):
        members = [f for f, l in zip(feats, labels) if l == name]
        member_ids = [i for i, l in zip(ids, labels) if l == name]
        segments[name] = {
            "creators": len(members),
            # Hidden ground truth from the generator: share created with a "rising" trajectory.
            "share_generated_as_rising": round(float(np.mean(
                [creators[i]["trajectory"] == "rising" for i in member_ids])), 2),
            "median_followers": int(np.median([m["followers_total"] for m in members])),
            "median_growth_6m_pct": round(100 * float(np.median([m["growth_6m"] for m in members])), 1),
            "median_engagement_rate_pct": round(100 * float(np.median([m["engagement_rate"] for m in members])), 2),
        }

    overall = np.array([results[i]["scores"]["overall"] for i in ids])
    report = {
        "generated_at": datetime.now(timezone.utc).isoformat(timespec="seconds"),
        "model_version": model.version,
        "creators": len(ids),
        "planted_fakes": int(y.sum()),
        "segmentation": {
            "algorithm": "K-Means on standardised [log followers, 6-month growth, engagement vs "
                         "the expected level for the account size], fitted on creators not "
                         f"flagged HIGH risk ({model.segment_fit_size} of {len(ids)})",
            "silhouette_by_k": {str(k): round(v, 4) for k, v in model.silhouette_by_k.items()},
            "chosen_k": int(model.kmeans.n_clusters),
            "chosen_silhouette": round(model.silhouette_by_k[model.kmeans.n_clusters], 4),
            "segments": segments,
        },
        "anomaly_detection": {
            "algorithm": "Isolation Forest (300 trees) + rule signals",
            "roc_auc_isolation_forest_score": round(float(roc_auc_score(y, raw)), 4),
            "methods": methods,
            "planted_pattern_detection": pattern_recall,
            "risk_level_counts": {lvl: int((risk == lvl).sum()) for lvl in ("LOW", "MEDIUM", "HIGH")},
        },
        "overall_score": {
            "genuine_median": round(float(np.median(overall[y == 0])), 1),
            "fake_median": round(float(np.median(overall[y == 1])), 1),
        },
    }
    return model, results, report


def intelligence_markdown(r: dict) -> str:
    seg = r["segmentation"]
    ad = r["anomaly_detection"]
    lines = [
        "# Creator Intelligence — evaluation",
        "",
        f"Generated {r['generated_at']} · model `{r['model_version']}` · "
        f"{r['creators']} creators, {r['planted_fakes']} planted fakes.",
        "",
        "## Segmentation (K-Means)",
        "",
        seg["algorithm"] + ".",
        "",
        "| k | silhouette |",
        "|---|---|",
        *[f"| {k} | {v} |" for k, v in seg["silhouette_by_k"].items()],
        "",
        f"Chosen **k = {seg['chosen_k']}** (best silhouette in 3–6, "
        f"{seg['chosen_silhouette']}).",
        "",
        "| Segment | Creators | Median followers | Median 6-month growth | Median engagement | "
        "Generated as 'rising' |",
        "|---|---|---|---|---|---|",
        *[f"| {n} | {s['creators']} | {s['median_followers']:,} | {s['median_growth_6m_pct']}% | "
          f"{s['median_engagement_rate_pct']}% | {round(100 * s['share_generated_as_rising'])}% |"
          for n, s in seg["segments"].items()],
        "",
        "The last column uses the generator's hidden trajectory label as a sanity check: the "
        "'Rising Creator' segment should be made almost entirely of creators generated as rising.",
        "",
        "## Anomaly detection on planted fakes",
        "",
        f"{ad['algorithm']}. ROC-AUC of the Isolation Forest score alone: "
        f"**{ad['roc_auc_isolation_forest_score']}**.",
        "",
        "| Method | Flagged | Precision | Recall | F1 |",
        "|---|---|---|---|---|",
        *[f"| {m} | {v['flagged']} | {v['precision']} | {v['recall']} | {v['f1']} |"
          for m, v in ad["methods"].items()],
        "",
        "Planted pattern → creators flagged HIGH:",
        "",
        *[f"- {p}: {v['flagged_high']} / {v['creators']}"
          for p, v in ad["planted_pattern_detection"].items()],
        "",
        f"Risk levels: {ad['risk_level_counts']}.",
        "",
        f"Median overall score — genuine: {r['overall_score']['genuine_median']}, "
        f"planted fakes: {r['overall_score']['fake_median']}.",
        "",
        "Caveat: the fakes are planted by db/seed.py with clear patterns (2+ of: follower spike, "
        "bought likes, low reach, foreign audience), so near-perfect detection here shows the "
        "pipeline works end to end; real-world fake accounts are subtler and would score lower.",
        "",
    ]
    return "\n".join(lines)


# ------------------------------------------------------------------------ prediction
def build_prediction_rows(campaigns, by_creator, intel_results):
    rows, Y, groups, creator_ids, contexts = [], {t: [] for t in TARGETS}, [], [], []
    summaries = {}
    for r in campaigns:
        cid = r["creator_id"]
        camp = campaign_from_row(r)
        key = (cid, camp["platform"])
        if key not in summaries:
            prof = next(p for p in by_creator[cid] if p["platform"] == camp["platform"])
            summaries[key] = recent_summary(camp["platform"], prof["snapshots"]) | {
                "audience": prof["audience"]}
        platform = summaries[key]
        res = intel_results[cid]
        intel = res["scores"] | {"riskLevel": res["risk"]["level"]}
        creator = {"niche": None, "location": None, "pricePerPost": None, "intelligence": intel}
        # niche/location/price come from creators.csv (joined below by the caller)
        creator.update(r["_creator"])
        comp = components(camp, creator, platform, history=None)
        rows.append(feature_row(camp, platform, intel, comp["facts"]))
        for t in TARGETS:
            Y[t].append(float(r[TARGET_COLUMN[t]]))
        groups.append(r["campaign_id"])
        creator_ids.append(cid)
        contexts.append({"weeksOfData": 26, "hasHistory": True, "riskLevel": intel["riskLevel"]})
    return rows, {t: np.array(v) for t, v in Y.items()}, np.array(groups), creator_ids, contexts


def evaluate_split(model: PredictionModel, X, Y, idx) -> dict:
    q = model.predict_quantiles(X[idx])
    out = {}
    for t in TARGETS:
        y = Y[t][idx]
        mid = q[t][:, 1]
        out[t] = {
            "MAE": round(float(mean_absolute_error(y, mid)), 1),
            "R2": round(float(r2_score(y, mid)), 4),
            "R2_log": round(float(r2_score(np.log1p(y), np.log1p(mid))), 4),
            "median_actual": round(float(np.median(y)), 1),
            "coverage_10_90": round(float(np.mean((y >= q[t][:, 0]) & (y <= q[t][:, 2]))), 3),
        }
    return out


def fit_calibrated(X, Y, groups, folds: int = 5):
    """
    Out-of-fold (by campaign) predictions → conformal calibration of the ranges, then a final
    model on all rows. Returns (model, out-of-fold log quantiles).
    """
    oof = {t: np.zeros((len(X), 3)) for t in TARGETS}
    for f_tr, f_te in GroupKFold(n_splits=folds).split(X, groups=groups):
        m = PredictionModel()
        m.fit(X[f_tr], {t: Y[t][f_tr] for t in TARGETS})
        for t, q in m.log_quantiles(X[f_te]).items():
            oof[t][f_te] = q
    model = PredictionModel()
    model.fit(X, Y)
    model.calibrate(oof, Y)
    return model, oof


def train_prediction(campaigns, by_creator, creators, intel_results):
    for r in campaigns:
        c = creators[r["creator_id"]]
        r["_creator"] = {"niche": c["niche"], "location": c["city"],
                         "pricePerPost": float(c["price_per_post"])}
    rows, Y, groups, creator_ids, _ = build_prediction_rows(campaigns, by_creator, intel_results)
    X = to_matrix(rows)

    # 1) Hold-out evaluation: 20% of campaigns never seen in training or calibration.
    tr, te = next(GroupShuffleSplit(n_splits=1, test_size=.2, random_state=7).split(X, groups=groups))
    holdout_model, _ = fit_calibrated(X[tr], {t: Y[t][tr] for t in TARGETS}, groups[tr])
    holdout = evaluate_split(holdout_model, X, Y, te)
    uncalibrated = PredictionModel()
    uncalibrated.models, uncalibrated.widen = holdout_model.models, {t: 0.0 for t in TARGETS}
    raw_coverage = {t: m["coverage_10_90"] for t, m in evaluate_split(uncalibrated, X, Y, te).items()}

    # Naive baseline for comparison: recent average reach/engagement x number of posts.
    eff = X[:, [i for i, f in enumerate(rows[0]) if f == "effective_posts"][0]]
    base_reach = np.expm1(X[:, list(rows[0]).index("log_avg_reach")]) * eff
    base_eng = np.expm1(X[:, list(rows[0]).index("log_avg_engagements")]) * eff
    baseline = {
        "reach_R2": round(float(r2_score(Y["reach"][te], base_reach[te])), 4),
        "engagement_R2": round(float(r2_score(Y["engagement"][te], base_eng[te])), 4),
        "reach_MAE": round(float(mean_absolute_error(Y["reach"][te], base_reach[te])), 1),
    }

    # 2) Final calibrated model on all data. Its out-of-fold predictions are what the model
    #    would have predicted for each past result without having seen that campaign; they
    #    become the "predicted" side of the seeded performance ratings.
    final, oof = fit_calibrated(X, Y, groups)
    past_predictions = []
    for i, (cid, camp_id) in enumerate(zip(creator_ids, groups)):
        row = {"campaign_id": camp_id, "creator_id": cid}
        for t in TARGETS:
            # Fold models are uncalibrated: widen like the live model does at predict time.
            q = oof[t][i] + np.array([-final.widen[t], 0.0, final.widen[t]])
            lo, mid, hi = np.maximum(np.expm1(q), 0)
            row |= {f"{t}_low": int(round(lo)), f"{t}_expected": int(round(mid)),
                    f"{t}_high": int(round(hi))}
        past_predictions.append(row)

    report = {
        "generated_at": datetime.now(timezone.utc).isoformat(timespec="seconds"),
        "model_version": final.version,
        "algorithm": "XGBoost quantile regression (10th/50th/90th percentile) on log1p(target)",
        "training_rows": int(len(rows)),
        "campaigns": int(len(set(groups))),
        "holdout_rows": int(len(te)),
        "features": len(rows[0]),
        "holdout_metrics": holdout,
        "holdout_coverage_before_calibration": raw_coverage,
        "calibration_margin_log": {t: round(v, 3) for t, v in final.widen.items()},
        "naive_baseline_holdout": baseline,
        "creators_with_history": len(set(creator_ids)),
    }
    return final, past_predictions, report


def prediction_markdown(r: dict) -> str:
    h = r["holdout_metrics"]
    b = r["naive_baseline_holdout"]
    return "\n".join([
        "# Performance prediction — evaluation",
        "",
        f"Generated {r['generated_at']} · model `{r['model_version']}`.",
        "",
        f"{r['algorithm']}. {r['training_rows']} creator results from {r['campaigns']} "
        f"past campaigns, {r['features']} features.",
        f"Evaluated on a hold-out set of {r['holdout_rows']} results from campaigns "
        "never seen in training (20% of campaigns).",
        "",
        "| Target | MAE | R² | R² (log scale) | Median actual | Share inside 10–90% range |",
        "|---|---|---|---|---|---|",
        *[f"| {t} | {m['MAE']:,} | {m['R2']} | {m['R2_log']} | {m['median_actual']:,} | "
          f"{m['coverage_10_90']} |" for t, m in h.items()],
        "",
        "Naive baseline (recent average reach / engagement × number of posts): "
        f"reach R² {b['reach_R2']}, engagement R² {b['engagement_R2']}, reach MAE {b['reach_MAE']:,}.",
        "",
        "The 10–90% range should contain about 80% of actual results. Raw XGBoost quantile "
        "ranges were too narrow (hold-out coverage before calibration: "
        + ", ".join(f"{t} {v}" for t, v in r["holdout_coverage_before_calibration"].items())
        + "), so they are widened by conformal calibration on out-of-fold predictions "
        "(margins on the log scale: "
        + ", ".join(f"{t} {v}" for t, v in r["calibration_margin_log"].items()) + ").",
        "",
        "R² on the raw scale is dominated by the few very large accounts; R² on the log scale "
        "shows how well relative differences between creators are predicted.",
        "",
    ])


# ------------------------------------------------------------------------ ratings
def rating_report(campaigns, past_predictions, creators) -> dict:
    """
    Sanity check of the performance rating on the seeded history: rates every past result
    with its out-of-fold prediction and compares genuine creators with the planted fakes
    (fakes convert at half the rate and deliver less reliably, so they should rate lower).
    """
    pred = {(p["campaign_id"], p["creator_id"]): p for p in past_predictions}
    by_creator = defaultdict(list)
    classes = defaultdict(int)
    expectations = defaultdict(int)
    for r in campaigns:
        p = pred[(r["campaign_id"], r["creator_id"])]
        predicted = {t: {"low": p[f"{t}_low"], "expected": p[f"{t}_expected"],
                         "high": p[f"{t}_high"]} for t in TARGETS}
        actual = {t: float(r[TARGET_COLUMN[t]]) for t in TARGETS}
        rating = rate_creator(r["objective"], predicted, actual, {
            "planned": int(r["deliverables_planned"]),
            "delivered": int(r["deliverables_delivered"]),
            "daysLate": int(r["days_late"])})
        classes[rating["classification"]] += 1
        expectations[rating["expectation"]] += 1
        by_creator[r["creator_id"]].append({"overallScore": rating["overallScore"],
                                            "performanceRatio": rating["performanceRatio"],
                                            "endedOn": r["ended_on"]})
    lt = {cid: long_term(v) for cid, v in by_creator.items()}
    fake = [lt[c]["score"] for c in lt if creators[c]["is_fake"] == "1"]
    real = [lt[c]["score"] for c in lt if creators[c]["is_fake"] != "1"]
    n = sum(classes.values())
    return {
        "generated_at": datetime.now(timezone.utc).isoformat(timespec="seconds"),
        "ratings": n,
        "creators_rated": len(lt),
        "classification_share": {k: round(classes[k] / n, 3)
                                 for k in ("Excellent", "Good", "Average", "Poor")},
        "expectation_share": {k: round(expectations[k] / n, 3) for k in ("ABOVE", "ON", "BELOW")},
        "long_term_score": {
            "genuine_median": round(float(np.median(real)), 1) if real else None,
            "fake_median": round(float(np.median(fake)), 1) if fake else None,
            "genuine_count": len(real), "fake_count": len(fake),
        },
    }


def rating_markdown(r: dict) -> str:
    lt = r["long_term_score"]
    return "\n".join([
        "# Post-campaign performance rating — sanity check",
        "",
        f"Generated {r['generated_at']}. {r['ratings']} past creator results rated, "
        f"{r['creators_rated']} creators with a long-term score.",
        "",
        "Each result is compared with the model's out-of-fold prediction (made without seeing "
        "that campaign) plus the delivery record. Formula: see ml-service/app/rating.py.",
        "",
        "| Classification | Share |", "|---|---|",
        *[f"| {k} | {v:.1%} |" for k, v in r["classification_share"].items()],
        "",
        "| Versus prediction | Share |", "|---|---|",
        *[f"| {k} | {v:.1%} |" for k, v in r["expectation_share"].items()],
        "",
        "Because the 10–90% ranges are calibrated, about 80% of results should be ON and "
        "about 10% each ABOVE / BELOW.",
        "",
        f"Median long-term score: genuine creators {lt['genuine_median']} "
        f"(n={lt['genuine_count']}), planted fakes {lt['fake_median']} (n={lt['fake_count']}).",
        "",
    ])


def main() -> None:
    MODELS_DIR.mkdir(exist_ok=True)
    NOTEBOOKS_DIR.mkdir(exist_ok=True)
    creators, by_creator, campaigns = load_dataset()
    print(f"Loaded {len(creators)} creators, {len(campaigns)} past campaign results")

    intel, intel_results, intel_report = train_intelligence(creators, by_creator)
    joblib.dump(intel, MODELS_DIR / "intelligence.joblib")
    (NOTEBOOKS_DIR / "intelligence_evaluation.json").write_text(json.dumps(intel_report, indent=2))
    (NOTEBOOKS_DIR / "intelligence_evaluation.md").write_text(intelligence_markdown(intel_report),
                                                              encoding="utf-8")
    ad = intel_report["anomaly_detection"]
    print(f"Intelligence: k={intel_report['segmentation']['chosen_k']} "
          f"silhouette={intel_report['segmentation']['chosen_silhouette']}, "
          f"anomaly ROC-AUC={ad['roc_auc_isolation_forest_score']}, "
          f"HIGH-risk F1={ad['methods']['Combined risk level = HIGH']['f1']}")

    pred, past_predictions, pred_report = train_prediction(campaigns, by_creator, creators,
                                                           intel_results)
    joblib.dump(pred, MODELS_DIR / "prediction.joblib")
    with open(DATA_DIR / "past_predictions.csv", "w", newline="", encoding="utf-8") as f:
        w = csv.DictWriter(f, fieldnames=list(past_predictions[0]))
        w.writeheader()
        w.writerows(past_predictions)
    (MODELS_DIR / "history.json").unlink(missing_ok=True)  # replaced by performance_ratings
    (NOTEBOOKS_DIR / "prediction_evaluation.json").write_text(json.dumps(pred_report, indent=2))
    (NOTEBOOKS_DIR / "prediction_evaluation.md").write_text(prediction_markdown(pred_report),
                                                            encoding="utf-8")
    for t, m in pred_report["holdout_metrics"].items():
        print(f"Prediction {t:<12} MAE={m['MAE']:>12,.1f}  R2={m['R2']:.3f}  "
              f"R2(log)={m['R2_log']:.3f}  coverage={m['coverage_10_90']}")
    rr = rating_report(campaigns, past_predictions, creators)
    (NOTEBOOKS_DIR / "rating_evaluation.json").write_text(json.dumps(rr, indent=2))
    (NOTEBOOKS_DIR / "rating_evaluation.md").write_text(rating_markdown(rr), encoding="utf-8")
    print(f"Ratings: {rr['classification_share']}  versus prediction: {rr['expectation_share']}  "
          f"long-term median genuine={rr['long_term_score']['genuine_median']} "
          f"fake={rr['long_term_score']['fake_median']}")
    print("Models saved to ml-service/models/, reports to ml-service/notebooks/")


if __name__ == "__main__":
    main()
