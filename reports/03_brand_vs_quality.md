# Can a regression separate brand from quality?

**Only partly.** If famous names inflate ratings, a regression that compares fragrances *across*
brands badly overstates how much people pay for quality. Comparing fragrances *within* the same
brand fixes that. But no regression on ratings can tell whether a famous brand is truly better
or just better rated.

> All data is synthetic. These results follow from the assumptions below. They are not
> facts about real fragrances.

## Method

- 1,000 simulated studies per setting, each with 30 brands and 5 fragrances per brand.
- Famous brands charge more. A **halo** adds stars to their ratings that have nothing to do with
  quality. A halo of 0.2 means a brand 1 SD more famous than average gets 0.2 extra stars.
- The planted truth: one extra star of quality raises the price by 22%.
- **Across brands:** controls for brand type (designer, niche, affordable), scent and concentration.
- **Within brands:** also gives every brand its own baseline price, so each fragrance is only
  compared with others from its own brand.

## Results

### 1. How much more do people pay for one extra star?

The typical study, with the range where 95% of studies land. The right answer is 22%.

| Halo (stars) | Across brands | Within brands |
|---|---|---|
| 0.0 | 22% (-2% to 48%) | 21% (5% to 40%) |
| 0.1 | 56% (27% to 92%) | 21% (5% to 40%) |
| 0.2 | 74% (44% to 110%) | 21% (5% to 40%) |
| 0.3 | 76% (50% to 105%) | 21% (5% to 40%) |
| 0.4 | 70% (50% to 90%) | 21% (5% to 40%) |

![Estimated price of one extra star, by halo](../outputs/figures/brand_vs_quality_1_price_per_star.png)

The within-brand answer is right on average, but one study of 150 fragrances is imprecise. It
detects the quality effect only 71% of the time.

### 2. If quality had no effect on price at all

How often each method would wrongly announce that it does. A sound method does so about 5% of the time.

| Halo (stars) | Across brands | Within brands |
|---|---|---|
| 0.0 | 4% | 4% |
| 0.1 | 76% | 4% |
| 0.2 | 99% | 4% |

### 3. What hype does to dupes

Here the halo is added to the original's rating. 27% of dupes truly are as good as their
original, and every fragrance has 1,000 votes.

| Halo (stars) | Dupes rated as good | Good dupes missed | Dupe wins on value, using ratings |
|---|---|---|---|
| 0.0 | 28% | 9% | 93% |
| 0.1 | 16% | 41% | 92% |
| 0.2 | 8% | 69% | 90% |
| 0.4 | 1% | 95% | 86% |

![Share of dupes rated as good as their original, by halo](../outputs/figures/brand_vs_quality_2_dupes.png)

More votes don't fix this, because every vote is biased the same way. The value verdict barely
moves (the true figure is 93%), since the price gap is so large.

## What no regression can fix

`R/test_functions.R` builds two different worlds that produce **exactly the same ratings and prices**:

1. Famous brands are no better, and hype adds 0.2 stars.
2. Famous brands truly are 0.2 stars better, with no hype and a slightly smaller charge for the name.

No analysis of ratings and prices can tell them apart. Blind tests could, because people would
rate the scent without seeing the name.

## Does it hold under other assumptions?

The right answer is 22% in every row.

| Change | Across brands | Within brands | Within brands detects it |
|---|---|---|---|
| Baseline (halo 0.2 stars) | 74% | 21% | 71% |
| 10 fragrances per brand | 74% | 21% | 96% |
| Prices are noisier | 74% | 21% | 43% |
| Brand names matter less for price | 42% | 21% | 71% |
| Famous brands really are 0.2 stars better, no halo | 84% | 21% | 71% |
| People also rate pricier bottles 0.1 stars higher | 100% | 52% | 100% |

The last row is where comparing within brands fails too. If people rate a bottle higher *because*
it costs more, price is driving the rating, and controlling for brand doesn't help.

## Main assumptions

Chosen by hand, not measured: 1 SD of fame raises prices by about 35%, true quality spreads by
0.30 stars, and every fragrance has at least 50 votes. Prices are retail, which is safe here because
discounts belong mostly to the brand.
