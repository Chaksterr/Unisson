-- Utilise le schéma tel quel (« gold ») au lieu de « <schéma_par_défaut>_gold ».
{% macro generate_schema_name(custom_schema_name, node) -%}
    {{ custom_schema_name if custom_schema_name else target.schema }}
{%- endmacro %}
