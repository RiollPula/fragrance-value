# Can you trust ratings with few votes?

**Not much below about 50 votes.** Bayesian adjustment roughly halves the error at 5 votes, but
it barely matters past 100. It isn't a cure: comparing two fragrances needs far more votes than
rating one.

> All data is synthetic. These results follow from the assumptions below. They are not
> facts about real fragrances.

## Method

- A fragrance's rating is its true quality plus noise that shrinks as votes grow.
- **Raw rating:** use the average as shown.
- **Adjusted rating:** pull it toward the typical fragrance, strongly with few votes and hardly
  at all with many. The typical fragrance is learned from each simulated study's own 150 noisy
  ratings, not from the planted truth.

## Results

### 1. How far off is a rating?

| Votes | Raw error (stars) | Adjusted error (stars) | Error cut |
|---|---|---|---|
| 5 | 0.49 | 0.26 | 47% |
| 10 | 0.35 | 0.23 | 33% |
| 50 | 0.15 | 0.14 | 11% |
| 100 | 0.11 | 0.10 | 5% |
| 1,000 | 0.03 | 0.03 | under 1% |

For scale, true quality itself varies by about 0.30 stars between fragrances.

![Rating error by number of votes](../outputs/figures/few_votes_1_error.png)

### 2. "Top 10" lists

Picking 10 of 150 fragrances, where vote counts run from a handful to thousands:

| Method | Truly in the top 10 | Rating shown | True quality |
|---|---|---|---|
| Raw ratings | 6.1 | 4.59 | 4.37 |
| Raw, at least 50 votes | 6.1 | 4.44 | 4.40 |
| Adjusted ratings | 6.8 | 4.42 | 4.42 |
| Perfect knowledge | 10 | 4.47 | 4.47 |

Raw lists oversell their winners by about 0.2 stars: some are there because of lucky votes.

### 3. "Rated as good as the original"

In this simulation, 28% of dupes truly are as good as their original. When the ratings say so,
how often is it true?

| Votes for the dupe | Raw | Adjusted toward a typical dupe | Adjusted toward its original |
|---|---|---|---|
| 5 | 43% | 41% | 55% |
| 50 | 70% | 71% | 77% |
| 200 | 83% | 84% | 86% |
| 1,000 | 91% | 92% | 92% |

![Share of dupe claims that are true, by votes](../outputs/figures/few_votes_2_dupe_claims.png)

- **Adjusting toward a typical dupe doesn't help here.** It ignores which fragrance is being copied.
- **Adjusting toward the dupe's own original does,** but it is cautious: at 50 votes it finds 65% of
  the dupes that truly are as good, against 78% for raw ratings.

## Does it hold under other assumptions?

Error cut from adjusting, compared with raw ratings:

| Change | 5 votes | 10 votes | 50 votes |
|---|---|---|---|
| Baseline | 47% | 34% | 11% |
| Fragrances differ less in quality | 62% | 50% | 20% |
| Fragrances differ more in quality | 36% | 24% | 6% |
| Vote spread guessed too low | 45% | 31% | 10% |
| Vote spread guessed too high | 45% | 31% | 4% |
| Votes are whole stars, 1 to 5 | 48% | 36% | 12% |
| Few-vote fragrances are really 0.3 stars worse | 31% | 17% | under 1% |

The last row is the main caution. If unpopular fragrances really are worse, adjusting pulls them
up too far and most of the benefit is lost.

## Main assumptions

Chosen by hand, not measured: single votes spread by 1.1 stars, true quality spreads by 0.30 stars
around 3.9, and voters are unbiased. Real voters may be swayed by brand, which is the next question.
Small differences from the figures (about 1 point) are simulation noise.
