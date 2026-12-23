# Do retail prices favor dupes?

**Yes, but in this simulation they rarely change the winner.** Dupes were the better
value in 97% of pairs at retail prices and 93% at discounter prices.

> All data is synthetic. These results follow from the assumptions below. They are not
> facts about real fragrances.

## Method

- 100,000 simulated original/dupe pairs. Each original gets a retail price and a
  discounter price, so both are judged on the same fragrances.
- **Value rule:** the dupe wins if the original costs more than its extra quality is worth.
  The main case is a buyer who pays 10% more for each extra 0.1 stars.
- Quality is the true value, not a noisy rating. Rating noise is the next question.

## Results

| Originals | Price vs dupe, retail | Price vs dupe, discounter | Dupe wins, retail | Dupe wins, discounter |
|---|---|---|---|---|
| All | 5.0x | 4.1x | 97% | 93% |
| Designer | 3.9x | 2.6x | 99% | 93% |
| Niche | 6.2x | 5.6x | 99.9% | 99.8% |
| Affordable (5% of pairs) | 1.1x | 0.8x | 45% | 26% |

![Price of the original as a multiple of its dupe](../outputs/figures/retail_vs_discounter_1_price_ratio.png)

1. **Retail prices tilt toward dupes.** A lower price on the original can only help it.
2. **The tilt is usually too small to matter.** The assumed discounts take 12-35% off, while
   originals cost about 5 times as much per ml. For originals to win half the time, every one
   would need a discount of about 77%.
3. **It matters when the contest is closer:** affordable originals, pricier dupes, or
   originals that are clearly better.

![Share of pairs where the dupe wins, by quality gap](../outputs/figures/retail_vs_discounter_2_quality_gap.png)

## Does it hold under other assumptions?

| Change | Dupe wins, retail | Dupe wins, discounter | Difference |
|---|---|---|---|
| Baseline | 97% | 93% | 3 points |
| Dupes cost twice as much | 87% | 77% | 11 points |
| Discounts 15 points deeper | 97% | 89% | 8 points |
| Dupes are 0.5 stars worse | 94% | 87% | 6 points |
| Dupes cost half as much | 99% | 99% | 1 point |

## Main assumptions

Chosen by hand, not measured: designer originals average about $1.30 per ml (EDT) and dupes
about $0.45; dupes are 0.15 stars worse on average; discounts average 35% for designer, 12% for
niche and 25% for affordable. The full list is in `data/synthetic/planted_effects.json` and
`R/functions.R`. Dupes are always priced at retail, and all bottles are 100 ml.
