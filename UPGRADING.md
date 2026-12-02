# Upgrading from 3.x to 4.0

Version 4.0 makes the facets much cheaper for PostgreSQL: they filter with semi-joins (`WHERE items.id IN (SELECT ...)`) instead of `JOIN` + `DISTINCT`.

**If you only use the facets of the gem** (`filter_with_list`, `filter_with_tree`…) without overriding them, the results do not change: update the gem, run your tests, done.
You can still read the "Clean up" section below to remove workarounds.

**If you wrote custom facets, or use `@facets.results` with conditions on an association**, read on.

## 1. Update the gem

```ruby
gem 'faceted_search', '~> 4.0'
```

```bash
bundle update faceted_search
```

## 2. Check your custom facets

`results` no longer adds a `DISTINCT`. A custom facet whose `add_scope` adds a `JOIN` on a `has_many` or habtm association now returns **duplicates** when an item matches several values.

Find them:

```bash
grep -rn "def add_scope" app/
```

Look for `joins`, `left_joins`, `includes(...).references` or `eager_load` in these methods.

Before (3.x):

```ruby
class Item::TagsFacet < FacetedSearch::Facets::List
  def add_scope(scope)
    return scope if params_array.blank?
    scope.joins(:tags).where(tags: { id: params_array })
  end
end
```

After (4.0), with a semi-join:

```ruby
class Item::TagsFacet < FacetedSearch::Facets::List
  def add_scope(scope)
    return scope if params_array.blank?
    ids = Item.unscoped.joins(:tags).where(tags: { id: params_array }).select(:id)
    scope.where(id: ids)
  end
end
```

The semi-join never multiplies rows, and it lets you filter several times on the same association (one facet per group of tags, for instance) without table aliases.

If the facet is a standard habtm or `has_many :through` association, you may not need a custom facet anymore:

```ruby
filter_with_list :tags, habtm: true, source: Tag.where(group: 'color'), param_name: :colors
filter_with_list :tags, habtm: true, source: Tag.where(group: 'size'), param_name: :sizes
```

### Not ready to rewrite them?

Get the `DISTINCT` back, globally in an initializer:

```ruby
# config/initializers/faceted_search.rb
FacetedSearch::Facets.distinct_results = true
```

or for one facets class only:

```ruby
class Item::Facets < FacetedSearch::Facets
  self.distinct_results = true
end
```

You keep the 3.x behavior, but also its cost (`DISTINCT` on all the columns of the results, for every `COUNT` and every page).

### Check for duplicates

In a test or a console, with filters matching several values:

```ruby
facets = Item::Facets.new(tags: "#{tag_1.id},#{tag_2.id}")
facets.results.count == facets.results.distinct.count # must be true
```

## 3. Check your code using the results

habtm facets do not join their association on the results anymore. Code adding conditions or an order on the table of the association now fails with `missing FROM-clause entry for table "kinds"`:

```ruby
# 3.x: worked because kinds was joined by the facet (only when the facet was selected)
@facets.results.where(kinds: { published: true })
```

Add the join yourself, or better, a semi-join:

```ruby
@facets.results.where(id: Item.joins(:kinds).where(kinds: { published: true }).select(:id))
```

## 4. Check the order of the values

The values of a list (`list`, `checkboxes`, `full_tree`) were in an undefined order, because of the `DISTINCT`. They are now in the order of the `source`.
If the order matters, give an ordered source:

```ruby
filter_with_list :kinds, habtm: true, source: Kind.order(:title)
```

## 5. Facets with `find_by`

Selected values are now found with `find_by` (they were found with `id`).
With `find_by: :slug` or `find_by: :title`, a selected value without results used to disappear from the facet, so it could not be unselected. It is now listed.
Nothing to do, unless you relied on this behavior.

## 6. Overridden methods

`FacetedSearch::Facets::DefaultList` has new protected methods: `results_for_values`, `values_with_results` and `ids_matching_params`.
If one of your facets defines a method with the same name, the gem will call yours: rename it, or check that it returns the same thing (see `app/models/faceted_search/facets/default_list.rb`).

`values` now returns a **loaded** relation for list and tree facets. You can still chain it (`facet.values.where(...)`), it runs a new query.

## Clean up

These workarounds are not needed anymore:

- **`DISTINCT` removed by hand**: an override of `results_except` returning `super.distinct(false)` can go.
- **`values` rewritten with a semi-join**, to avoid `SELECT DISTINCT ... JOIN`: the gem does it now. For a `belongs_to` facet, it does not join anything (`WHERE styles.id IN (SELECT items.style_id ...)`).
- **habtm `add_scope` rewritten with a semi-join**, or with table aliases to filter twice on the same table: the gem does it now, use `param_name` to declare several facets on the same association.
- **Partials loading the values once** (`values = facet.values.to_a`): `facet.values` is loaded and memoized, `any?`, `each` and `length` do not run other queries.
- **An ordered model breaking the facets** (`@model = Item.order(:title)`): ordering is now removed from the subqueries.

Remove them one at a time, and compare the results and the values of the facets before and after on a few combinations of filters.

## While you are at it: robots

Each combination of filters is a distinct URL. If robots crawl them, they run several queries per page.
Add `noindex, follow` on filtered pages, `Disallow: /*facets` in `robots.txt`, and throttle by IP: see the "Robots" section of the [README](README.md#robots).
