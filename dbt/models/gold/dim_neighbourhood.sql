-- Une ligne par arrondissement, avec quelques indicateurs.
select
    n.neighbourhood,
    count(f.listing_id)                                              as nb_listings,
    count(distinct f.host_id)                                        as nb_hosts,
    avg(f.price)                                                     as avg_price,
    avg(case when f.room_type = 'Entire home/apt' then 1.0 else 0.0 end) as pct_entire_home
from {{ source('silver', 'neighbourhoods') }} n
left join {{ ref('fact_listing') }} f on f.neighbourhood = n.neighbourhood
group by n.neighbourhood
