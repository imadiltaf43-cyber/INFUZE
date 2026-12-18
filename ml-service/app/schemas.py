"""Request bodies for the ML endpoints (camelCase, as sent by the Node API)."""

from __future__ import annotations

from typing import Literal

from pydantic import BaseModel, Field, model_validator

Platform = Literal["instagram", "tiktok", "youtube"]
RiskLevel = Literal["LOW", "MEDIUM", "HIGH"]


class MetricIn(BaseModel):
    recordedAt: str
    followers: float = Field(ge=0)
    avgReach: float = Field(default=0, ge=0)
    avgLikes: float = Field(default=0, ge=0)
    avgComments: float = Field(default=0, ge=0)
    postCount: float = Field(default=0, ge=0)


class ProfileIn(BaseModel):
    platform: Platform
    audience: dict = Field(default_factory=dict)
    metrics: list[MetricIn]


class PastRatingIn(BaseModel):
    """One stored performance rating (Node sends the creator's rating history)."""
    overallScore: float = Field(ge=0, le=100)
    performanceRatio: float = Field(gt=0)
    endedOn: str


class AnalyzeRequest(BaseModel):
    creatorId: str
    profiles: list[ProfileIn] = Field(min_length=1)
    ratings: list[PastRatingIn] = Field(default_factory=list)


class HistoryIn(BaseModel):
    """Long-term creator history (from creator_intelligence.features.history)."""
    campaigns: int = 0
    score: float | None = None
    performanceRatio: float | None = None


class IntelligenceIn(BaseModel):
    audienceQuality: float = 50
    engagementReliability: float = 50
    reachReliability: float = 50
    growthStability: float = 50
    overallScore: float = 50
    riskLevel: RiskLevel = "MEDIUM"


class PlatformIn(BaseModel):
    """Latest followers + averages of the last ~4 weekly snapshots on one platform."""
    platform: Platform
    audience: dict = Field(default_factory=dict)
    followers: float = Field(ge=0)
    avgReach: float = Field(ge=0)
    avgLikes: float = Field(ge=0)
    avgComments: float = Field(ge=0)


class CreatorIn(BaseModel):
    creatorId: str
    niche: str | None = None
    location: str | None = None
    pricePerPost: float | None = None
    weeksOfData: int = 26
    intelligence: IntelligenceIn = Field(default_factory=IntelligenceIn)
    history: HistoryIn | None = None
    platforms: list[PlatformIn] = Field(min_length=1)


class CampaignIn(BaseModel):
    niches: list[str] = Field(min_length=1)
    objective: str
    platform: Platform
    ageMin: int = Field(ge=13, le=65)
    ageMax: int = Field(ge=13, le=65)
    cities: list[str] = Field(default_factory=list)  # empty = all of Pakistan
    budget: float = Field(gt=0)
    creatorCount: int = Field(ge=1, le=50)
    deliverables: dict[str, int]

    @model_validator(mode="after")
    def check(self):
        if self.ageMax < self.ageMin:
            raise ValueError("ageMax must be >= ageMin")
        if sum(self.deliverables.values()) <= 0:
            raise ValueError("at least one deliverable is required")
        return self


class MatchRequest(BaseModel):
    campaign: CampaignIn
    creators: list[CreatorIn]
    limit: int = Field(default=20, ge=1, le=100)
    excludeHighRisk: bool = True


class PredictRequest(BaseModel):
    campaign: CampaignIn
    creators: list[CreatorIn] = Field(max_length=100)


class RangeIn(BaseModel):
    low: float = Field(ge=0)
    expected: float = Field(ge=0)
    high: float = Field(ge=0)


class ActualIn(BaseModel):
    reach: float | None = Field(default=None, ge=0)
    engagement: float | None = Field(default=None, ge=0)
    clicks: float | None = Field(default=None, ge=0)
    conversions: float | None = Field(default=None, ge=0)


class DeliveryIn(BaseModel):
    planned: int | None = Field(default=None, ge=0)
    delivered: int | None = Field(default=None, ge=0)
    daysLate: int | None = Field(default=None, ge=0)


class ResultIn(BaseModel):
    creatorId: str
    predicted: dict[str, RangeIn]
    actual: ActualIn
    delivery: DeliveryIn | None = None


class CampaignResultsIn(BaseModel):
    campaignId: str
    objective: str
    results: list[ResultIn] = Field(min_length=1)


class EvaluateRequest(BaseModel):
    """One or more completed campaigns (batch, so the seeded history is one call per page)."""
    campaigns: list[CampaignResultsIn] = Field(min_length=1, max_length=500)


class OptimizeCandidateIn(BaseModel):
    creatorId: str
    name: str | None = None
    niche: str | None = None
    location: str | None = None
    segment: str | None = None
    cost: float | None = Field(default=None, ge=0)
    matchScore: float | None = None
    riskLevel: str | None = None
    prediction: dict[str, RangeIn] | None = None


class OptimizeRequest(BaseModel):
    """MLService.optimizeCombination(constraints) (UC-08)."""
    goal: Literal["MAX_REACH", "MAX_CONVERSIONS", "MAX_ENGAGEMENT", "BALANCED"]
    budget: float = Field(gt=0)
    creatorCount: int = Field(ge=1, le=20)
    riskLimit: Literal["LOW", "MEDIUM"] = "MEDIUM"
    dedupe: bool = True
    candidates: list[OptimizeCandidateIn] = Field(min_length=1, max_length=50)
