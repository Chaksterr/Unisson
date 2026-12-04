-- Une ligne par voyageur, avec les variables RFM (Récence, Fréquence, diversité).
with ref_date as (
    select max(review_date) as as_of from {{ ref('fact_review') }}
)

select
    r.reviewer_id,
    min(r.review_date)                                  as first_review_date,
    max(r.review_date)                                  as last_review_date,
    datediff(max(d.as_of), max(r.review_date))          as recency_days,
    count(*)                                            as nb_reviews,
    count(distinct r.listing_id)                        as nb_listings,
    count(distinct r.neighbourhood)                     as nb_neighbourhoods
from {{ ref('fact_review') }} r
cross join ref_date d
group by r.reviewer_id
