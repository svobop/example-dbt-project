{% macro generate_schema_name(custom_schema_name, node) %}

    {% set default_schema = target.schema %}

    {#
        Seeds always land in their literal custom schema (e.g. `raw`),
        completely independent of the target environment. This ensures
        that all environments read source data from the same `raw` schema.
    #}
    {% if node.resource_type == 'seed' %}
        {{ custom_schema_name | trim }}

    {#
        Models with no custom schema override go straight to the target
        schema (dev / ci / staging / prod), keeping each environment
        fully isolated.
    #}
    {% elif custom_schema_name is none %}
        {{ default_schema }}

    {#
        Models that declare a custom schema (e.g. `+schema: finance`) get
        prefixed with the target schema so every environment stays isolated:
            dev       → dev_finance
            ci        → pr_42_finance
            staging   → staging_finance
            prod      → prod_finance
    #}
    {% else %}
        {{ default_schema }}_{{ custom_schema_name | trim }}

    {% endif %}

{% endmacro %}
