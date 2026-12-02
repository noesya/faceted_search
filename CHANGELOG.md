# Changelog

## 4.0.0

Facets are much cheaper for the database: no more `JOIN` + `DISTINCT`, only semi-joins (`WHERE id IN (subquery)`).

### Breaking changes

See [UPGRADING.md](UPGRADING.md) for the migration from 3.x.

- `FacetedSearch::Facets#results` (and `results_except`) no longer add a `DISTINCT`.
  The facets of the gem do not multiply rows anymore, but a custom facet whose `add_scope` adds a `JOIN` would now return duplicates.
  Rewrite it with a semi-join (see the README), or get the previous behavior back with `FacetedSearch::Facets.distinct_results = true` (globally) or `MyModel::Facets.distinct_results = true` (for one facets class).
- habtm facets (`habtm: true`) filter with `WHERE items.id IN (SELECT items.id FROM items INNER JOIN ... WHERE kinds.id IN (...))` instead of joining the association on the results.
  Code relying on the joined table being present in `results` (for instance ordering by a column of the association) must add its own join.
- The values of list facets (`list`, `checkboxes`, `full_tree`) are computed with a semi-join, without `DISTINCT`. Their order is now the order of the `source` (it was undefined before, because of the `DISTINCT`): add an `order` to the source if needed.
- Selected values are found with `find_by` instead of `id`. With a facet like `find_by: :title`, a selected value without results is now listed (and can be unselected); it disappeared before.

### Improvements

- belongs_to facets compute their values without any join (`WHERE styles.id IN (SELECT items.style_id FROM items WHERE ...)`).
- Several habtm facets on the same association can be combined (AND between facets, OR between the values of a facet), without table aliases.
- The model given to the facets can be ordered: orderings are removed from the subqueries.
- `primitive_list` and `date` facets pluck distinct values of their column only.
- The values of list and tree facets are a loaded and memoized relation: `any?`, `each` and `length` in the partials do not run other queries (they ran one query each). `Tree#selected_object` is memoized too.
- README: all facets and options, custom facets, performance, robots (`noindex, follow`, `robots.txt`, throttling), upgrading, development.

### Development

- The test suite runs with Rails 8.0 and Ruby 4.0, without warnings (Minitest < 6, `fixture_paths`, Bundler 4, `tsort`).
- The dummy app runs again in development (Sprockets and Dart Sass), with Rails 8.0 defaults.
- New tests: semi-joins, values of the facets, custom facets, options, paths, trees.
