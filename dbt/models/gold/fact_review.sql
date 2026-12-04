-- Une ligne par avis. Pas de nom ni de commentaire (RGPD).
select
    r.review_id,
    r.listing_id,
    r.reviewer_id,
    r.review_date,
    f.host_id,
    f.neighbourhood
from {{ source('silver', 'reviews') }} r
left join {{ ref('fact_listing') }} f on f.listing_id = r.listing_id
