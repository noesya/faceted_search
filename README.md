# FacetedSearch
All you need to create a faceted search, as simple as possible

[![Maintainability](https://qlty.sh/badges/42826402-b514-4e5a-8181-f4e51cb24fbf/maintainability.svg)](https://qlty.sh/gh/noesya/projects/faceted_search)

## Installation
Add this line to your application's Gemfile:

```ruby
gem 'faceted_search'
```

And then execute:
```bash
$ bundle
```

Or install it yourself as:
```bash
$ gem install faceted_search
```

Requirements:

- Rails 5.2 or newer (the test suite runs with Rails 8.0 and Ruby 4.0)
- PostgreSQL (text facets use `ILIKE`, date facets use `EXTRACT`)

## Getting started

The partials use [Bootstrap](https://getbootstrap.com) classes and [Font Awesome](https://fontawesome.com) icons.

With Sprockets and Sass (`sassc-rails` or `dartsass-sprockets`), add them to your `app/assets/stylesheets/application.sass`:
```
@import 'bootstrap'
@import 'font-awesome-sprockets'
@import 'font-awesome'
```

With `cssbundling-rails` or `importmap-rails`, install them the usual way (`bootstrap` and `@fortawesome/fontawesome-free` packages, or their CDN): the gem only needs the CSS.

Create a model defining your facets:

    class Item::Facets < FacetedSearch::Facets
      def initialize(params)
        super
        @model = Item.all
        filter_with_text :title
        filter_with_list :products, {
          find_by: :title,
          habtm: true
        }
        filter_with_list :kinds, {
          habtm: true
        }
        filter_with_list :style, {
          habtm: false
        }
        filter_with_boolean :active

        # Categories, one level at a time
        filter_with_tree :categories, {
          habtm: true,
          children_scope: Proc.new { |children|
            children.order(:title)
          }
        }
        # Or the whole tree of categories:
        # filter_with_full_tree :categories, {
        #   habtm: true
        # }
        # Or the whole tree, with searchable (SEO) category pages:
        # filter_with_full_tree :categories, {
        #   habtm: true,
        #   searchable: true,
        #   path_pattern: Proc.new { |category_id|
        #     Rails.application.routes.url_helpers.category_path(category_id)
        #   }
        # }
        # Use only one of them, or give them different param_name.

        # Filter with range input
        filter_with_range :distance, {
          min: 10,
          max: 200,
          step: 10,
          default_value: 50,
          hide_in_selected: true
        }
      end
    end

The model can be ordered: the ordering is removed from the subqueries used to compute the facets.

In your controller, use it:

    @facets = Item::Facets.new params[:facets]
    @items = @facets.results.order(:title).page params[:page]


In your view, do something like that (with bootstrap):

    <div class="row">
      <div class="col-md-3">
        <%= render 'faceted_search/facets', facets: @facets %>
      </div>
      <div class="col-md-9">
        <div class="row">
          <% @items.each do |item| %>
            <div class="col-md-4">
              <h2><%= item %></h2>
              <p>Products: <%= item.products.join(', ') %></p>
              <p>Categories: <%= item.categories.join(', ') %></p>
              <p>Kinds: <%= item.kinds.join(', ') %></p>
            </div>
          <% end %>
        </div>
      </div>
    </div>

If you need, you can add an anchor to the links:

    <%= render 'faceted_search/facets', facets: @facets, anchor: "#identifier" %>

The parameters look like `?facets[kinds]=1,2&facets[style]=3`.
Inside a facet, the values are combined with an OR; between facets, with an AND.

## Facets

| Method | Filters | Values listed |
|---|---|---|
| `filter_with_text` | `ILIKE '%term%'` on a column (with `unaccent` if the extension is enabled) | A search field |
| `filter_with_boolean` | `column = true` when checked | A checkbox |
| `filter_with_list` | An association (`belongs_to`, or `has_and_belongs_to_many` / `has_many :through` with `habtm: true`) | Values of the source having results, as links |
| `filter_with_checkboxes` | Same as `filter_with_list` | Same, as checkboxes |
| `filter_with_tree` | Same as `filter_with_list` | Root values, then the children of the selected value |
| `filter_with_full_tree` | Same as `filter_with_list` | The whole tree of values having results |
| `filter_with_primitive_list` | A column (`field IN (...)`) | Distinct values of the column in the results |
| `filter_with_date` | The year of a date column | Years present in the results |
| `filter_with_range` | `column = value` | A range input |

### Options for all facets

| Option | Default | Description |
|---|---|---|
| `title` | Humanized name | Title displayed above the facet |
| `param_name` | The name | Name of the parameter, needed to filter twice on the same association |
| `ignore_scope` | `false` | The facet is displayed but does not filter the results |
| `hide_in_selected` | `false` | Do not show the selected values above the facets |
| `searchable` | `false` | Links without `rel="nofollow"` |
| `path_pattern` | | Proc building a path from a value, for SEO-friendly URLs |

### Options for lists (`list`, `checkboxes`, `tree`, `full_tree`)

| Option | Default | Description |
|---|---|---|
| `source` | `Kind.all` for `:kinds` | Values that can be listed, with their order. With `habtm: true`, the source model needs an association named after the table of the model (`has_and_belongs_to_many :items` or `has_many :items, through: ...`) |
| `habtm` | `false` | `true` for a `has_and_belongs_to_many` or `has_many :through` association, `false` for a `belongs_to` |
| `find_by` | `:id` | Column used in the parameters (`find_by: :slug` gives `facets[kinds]=blue,red`) |
| `display_method` | `to_s` | Proc returning the label of a value |
| `children_scope` | | (tree only) Proc applied to the children of the selected value, for instance to order them |

The source of a tree needs a `root` scope (`scope :root, -> { where(parent: nil) }`) and a `children` association.

### Options for other facets

| Facet | Option | Description |
|---|---|---|
| `primitive_list` | `field` (required) | Column to filter, like `'items.color'` |
| `primitive_list` | `source` | Relation used to list the values, instead of the results |
| `primitive_list`, `date` | `order` | `:asc` (default) or `:desc` |
| `date` | `source` | Array of years, instead of the years present in the results |
| `text` | `placeholder` | Placeholder of the search field |
| `range` | `min`, `max`, `step`, `default_value` | Range input settings (defaults: 0, 100, 1, `min`) |

### Several facets on the same association

Use `param_name` to filter twice on the same association:

    filter_with_list :tags, habtm: true, source: Tag.where(group: 'color'), param_name: :colors
    filter_with_list :tags, habtm: true, source: Tag.where(group: 'size'), param_name: :sizes

`?facets[colors]=1,2&facets[sizes]=3` gives the items tagged (1 OR 2) AND 3.

### Custom facets

Inherit from a facet class and override `add_scope` (and `values` if needed):

    class Item::TagsFacet < FacetedSearch::Facets::List
      def add_scope(scope)
        return scope if params_array.blank?
        ids = Item.unscoped.joins(:tags).where(tags: { id: params_array }).select(:id)
        scope.where(id: ids)
      end
    end

    class Item::Facets < FacetedSearch::Facets
      def initialize(params)
        super
        @model = Item.all
        add_facet Item::TagsFacet, :tags, { title: 'Tags' }
      end
    end

Partials are chosen with `kind`: override it to reuse the partials of another facet, or add your own partials in `app/views/faceted_search/facets/<kind>/_all.html.erb` and `_selected.html.erb`.

## Performance: semi-joins, no DISTINCT

Since version 4, facets filter with semi-joins (`WHERE items.id IN (SELECT ...)`) instead of joins.
Rows are never multiplied, so the results do not need a `DISTINCT`, and `COUNT`, ordering and pagination stay cheap.
Several facets on the same association (or the same table) can be combined: an AND between facets, an OR between the values of one facet.

If you wrote a custom facet whose `add_scope` adds a `JOIN` that multiplies the rows, you will get duplicates.
The best fix is to use a semi-join in this facet, as in the custom facet above.
Otherwise, you can get the `DISTINCT` back, globally (in an initializer) or for one facets class:

    FacetedSearch::Facets.distinct_results = true
    Item::Facets.distinct_results = true

The values of a facet are loaded with one query and memoized: in your own partials, `facet.values.any?`, `each` and `length` do not run other queries.

## Robots

Each combination of filters is a distinct URL, so robots can crawl an almost infinite number of pages, each running several queries.
Links are `rel="nofollow"` (unless the facet is `searchable`), but it is not enough:

- Add `noindex, follow` on filtered pages:

        <% if @facets.has_params? %>
          <meta name="robots" content="noindex, follow">
        <% end %>

- Disallow the filtered URLs in `robots.txt`:

        User-agent: *
        Disallow: /*facets

- Throttle requests by IP, for instance with [Rack::Attack](https://github.com/rack/rack-attack):

        Rack::Attack.throttle('facets/ip', limit: 30, period: 1.minute) do |request|
          request.ip if request.query_string.include?('facets')
        end

- Limit the number of selected values (see below), and block the requests beyond the limit.

### Limit of selected values

A human rarely selects more than a few values, robots crawl combinations of dozens.
By default, 10 values can be selected at once, all facets together (text facets are not counted).
When the limit is reached, the partials do not link to other values anymore (they are displayed as text, checkboxes are disabled), and selected values can still be unselected.

Change the limit, or remove it with `nil`, globally (in an initializer) or for one facets class:

    FacetedSearch::Facets.max_selected_values = 5
    Item::Facets.max_selected_values = 20
    FacetedSearch::Facets.max_selected_values = nil

Requests beyond the limit do not come from the links of the partials. Refuse them in the controller:

    @facets = Item::Facets.new params[:facets]
    return head :bad_request if @facets.too_many_selected_values?

Or earlier, without building the facets nor reaching Rails, with Rack::Attack.
Values are counted in the raw params, so give the params of the text facets in `except` (a search with commas is not a list):

    Rack::Attack.blocklist('facets/too many values') do |request|
      next false unless request.query_string.include?('facets')
      facets = Rack::Utils.parse_nested_query(request.query_string)['facets'] rescue nil
      Item::Facets.too_many_selected_values?(facets, except: [:title])
    end

In your own partials, use `facet.value_selectable?(value)` (lists) or `facet.selectable?` (booleans), `facets.can_select_more?` and `facets.selected_values_count`.

## Upgrading to 4.0

If you only use the facets of the gem, the results do not change.
Custom facets doing a `JOIN`, and code adding conditions on an association to `results`, need a change.
See [UPGRADING.md](UPGRADING.md) for the step by step migration, and the [CHANGELOG](CHANGELOG.md) for details.

## Note about full tree

Tagging must be logical in order to use filter_with_full_tree.
With these categories:

    Blues
        Chicago blues
        Delta Blues
        Memphis Blues
    Jazz
        Free jazz
        Swing
        Latin jazz

If something is tagged as "Delta blues", it MUST be tagged as "Blues" as well.
Otherwise, it creates very odd comportments (selecting "Blues" does not show the object, whereas it is "Delta blues").
There is no inference whatsoever, so the data MUST be clean.

The HTML code is ready for [Nestable2](https://github.com/RamonSmit/Nestable2) implementation. If you want to use this library, add the [CSS](https://github.com/RamonSmit/Nestable2/blob/master/dist/jquery.nestable.min.css) & [JS](https://github.com/RamonSmit/Nestable2/blob/master/dist/jquery.nestable.min.js) in your `vendor` folder and import them in `application.sass` & `application.js`.

## Development

### Requirements

- Ruby 3.2 or newer (the suite runs with Ruby 4.0) and Bundler 4
- PostgreSQL running locally, with a user allowed to create databases (the dummy app connects with the default socket, see `test/dummy/config/database.yml`)

Install the dependencies:

```bash
bundle install
```

### Running the tests

Create the test database once (and again after a schema change):

```bash
cd test/dummy && RAILS_ENV=test bundle exec bin/rails db:create db:schema:load && cd ../..
```

Run all the tests:

```bash
bin/test
```

Run one file, or one test by its line:

```bash
bin/test test/semi_joins_test.rb
```

```bash
bin/test test/semi_joins_test.rb:56
```

`bundle exec rake test` works too.

The tests use the fixtures of `test/fixtures` and the models of the dummy app (`test/dummy/app/models`), with the facets defined in `test/dummy/app/models/item/facets.rb`:

- `test/faceted_search_test.rb`: results of the main combinations of filters
- `test/semi_joins_test.rb`: habtm facets combined, OR inside a facet, values of the facets, `COUNT` without `DISTINCT`, queries run by the partials
- `test/facets_behavior_test.rb`: `find_by`, custom sources and facets, options, paths, trees
- `test/max_selected_values_test.rb`: limit of selected values, count, partials at the limit

### Trying the dummy app

The dummy app shows the facets of `Item::Facets` on its home page, with Bootstrap. Create its development database with sample data once:

```bash
cd test/dummy && bundle exec bin/rails db:create db:schema:load db:seed && cd ../..
```

Start it:

```bash
cd test/dummy && bundle exec bin/rails server
```

Then open http://localhost:3000.

## License
The gem is available as open source under the terms of the [MIT License](https://opensource.org/licenses/MIT).
