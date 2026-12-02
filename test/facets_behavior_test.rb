require 'test_helper'

# A custom facet written for 3.x: it still adds a JOIN that multiplies the rows
class LegacyJoinKindsFacet < FacetedSearch::Facets::List
  def add_scope(scope)
    return scope if params_array.blank?
    scope.joins(:kinds).where(kinds: { id: params_array })
  end
end

# The same facet, rewritten with a semi-join as recommended in the README
class SemiJoinKindsFacet < FacetedSearch::Facets::List
  def add_scope(scope)
    return scope if params_array.blank?
    ids = Item.unscoped.joins(:kinds).where(kinds: { id: params_array }).select(:id)
    scope.where(id: ids)
  end
end

class Item::CustomFacets < FacetedSearch::Facets
  def initialize(params)
    super
    @model = Item.all
    add_facet LegacyJoinKindsFacet, :kinds, { param_name: :legacy_kinds }
    add_facet SemiJoinKindsFacet, :kinds, { param_name: :semi_join_kinds }
  end
end

class Item::SourceFacets < FacetedSearch::Facets
  def initialize(params)
    super
    @model = Item.all
    filter_with_list :kinds, habtm: true, source: Kind.order(title: :desc)
    filter_with_list :products, habtm: true, find_by: :title,
                                source: Product.where(title: ['Product 1', 'Product 2']).order(:title)
    filter_with_list :style, source: Style.order(title: :desc)
    filter_with_boolean :active, ignore_scope: true
  end
end

class Item::TreeFacets < FacetedSearch::Facets
  def initialize(params)
    super
    @model = Item.all
    filter_with_tree :categories, habtm: true,
                                  children_scope: Proc.new { |children| children.order(:title) }
  end
end

class Item::ArrayTreeFacets < FacetedSearch::Facets
  def initialize(params)
    super
    @model = Item.all
    filter_with_tree :categories, habtm: true,
                                  children_scope: Proc.new { |children| children.sort_by(&:title).reverse }
  end
end

class Item::DateFacets < FacetedSearch::Facets
  def initialize(params)
    super
    @model = Item.all
    filter_with_date :created_at
    filter_with_primitive_list :titles, field: 'items.title'
  end
end

class FacetedSearch::FacetsBehaviorTest < ActiveSupport::TestCase
  def facet(facets, param_name)
    facets.list.detect { |f| f.param_name == param_name }
  end

  def titles(records)
    records.map(&:title)
  end

  def count_queries
    count = 0
    callback = ->(*, payload) { count += 1 unless payload[:name] == 'SCHEMA' }
    ActiveSupport::Notifications.subscribed(callback, 'sql.active_record') { yield }
    count
  end

  def render_facets(facets)
    ApplicationController.render(partial: 'faceted_search/facets', locals: { facets: facets })
  end

  # find_by

  test "OR between values of a habtm facet found by title" do
    facets = Item::Facets.new(products: 'Product 1,Product 3')
    assert_equal ['Item 1', 'Item 2', 'Item 5'], titles(facets.results).sort
    assert_equal 3, facets.results.count
  end

  test "a selected value found by title without results stays listed" do
    # item_2 is the only one with product_3, it has no kind
    facets = Item::Facets.new(products: 'Product 3', kinds: "#{kinds(:kind_1).id}")
    assert_equal 0, facets.results.count
    # Items with kind_1: item_4, item_5 (product_1, product_2), plus the selected product_3
    assert_equal ['Product 1', 'Product 2', 'Product 3'], titles(facet(facets, :products).values).sort
  end

  test "a selected value found by title without results can be unselected" do
    facets = Item::Facets.new(products: 'Product 3', kinds: "#{kinds(:kind_1).id}")
    html = render_facets(facets)
    # The badge of the selected value, linking to the page without it
    assert_match(/faceted__facet-selected__value">\s*Product 3/, html)
    assert_includes html, "href=\"?facets&amp;facets[kinds]=#{kinds(:kind_1).id}\""
  end

  # Custom source

  test "values follow the order of the source" do
    facets = Item::SourceFacets.new({})
    assert_equal ['Kind 3', 'Kind 2', 'Kind 1'], titles(facet(facets, :kinds).values)
    assert_equal ['Style 2', 'Style 1'], titles(facet(facets, :style).values)
  end

  test "values follow the order of the source with selected values" do
    facets = Item::SourceFacets.new(kinds: "#{kinds(:kind_3).id}", style: "#{styles(:style_1).id}")
    # Items with style_1: item_1 (kind_2), item_2; plus the selected kind_3
    assert_equal ['Kind 3', 'Kind 2'], titles(facet(facets, :kinds).values)
  end

  test "values are limited to the source" do
    facets = Item::SourceFacets.new({})
    assert_equal ['Product 1', 'Product 2'], titles(facet(facets, :products).values)
  end

  test "belongs_to values do not join anything" do
    facets = Item::Facets.new(kinds: "#{kinds(:kind_1).id}")
    sql = facet(facets, :style).values.to_sql
    refute_match(/JOIN/i, sql.split(' WHERE ').first)
    assert_match(/SELECT "items"\."style_id" FROM "items"/, sql)
  end

  # Custom facets

  test "a custom facet with a JOIN returns duplicates without distinct_results" do
    # item_4 has kind_1 and kind_3
    facets = Item::CustomFacets.new(legacy_kinds: "#{kinds(:kind_1).id},#{kinds(:kind_3).id}")
    assert_equal ['Item 4', 'Item 4', 'Item 5'], titles(facets.results).sort
  end

  test "a custom facet with a JOIN works with distinct_results" do
    Item::CustomFacets.distinct_results = true
    facets = Item::CustomFacets.new(legacy_kinds: "#{kinds(:kind_1).id},#{kinds(:kind_3).id}")
    assert_equal ['Item 4', 'Item 5'], titles(facets.results).sort
    assert_equal 2, facets.results.count
  ensure
    Item::CustomFacets.distinct_results = false
  end

  test "a custom facet with a semi-join works without distinct_results" do
    facets = Item::CustomFacets.new(semi_join_kinds: "#{kinds(:kind_1).id},#{kinds(:kind_3).id}")
    assert_equal ['Item 4', 'Item 5'], titles(facets.results).sort
    assert_equal 2, facets.results.count
  end

  # Options

  test "ignore_scope does not filter the results" do
    items(:item_1).update!(active: false)
    facets = Item::SourceFacets.new(active: 'true')
    assert_equal 6, facets.results.count
  end

  # Results

  test "results combine text, boolean and habtm facets" do
    facets = Item::Facets.new(title: 'Item', active: 'true', kinds: "#{kinds(:kind_1).id}")
    assert_equal ['Item 4'], titles(facets.results)
  end

  test "results can be ordered and paginated" do
    facets = Item::Facets.new(kinds: "#{kinds(:kind_1).id},#{kinds(:kind_2).id},#{kinds(:kind_3).id}")
    assert_equal ['Item 5', 'Item 4'], titles(facets.results.order(title: :desc).limit(2))
    assert_equal ['Item 4'], titles(facets.results.order(:title).offset(1).limit(1))
  end

  test "results accept ActionController::Parameters" do
    params = ActionController::Parameters.new(kinds: "#{kinds(:kind_1).id}")
    facets = Item::Facets.new(params)
    assert_equal ['Item 4', 'Item 5'], titles(facets.results).sort
  end

  test "results filtered by year" do
    items(:item_6).update_columns(created_at: Time.zone.local(2020, 6, 1))
    facets = Item::DateFacets.new(created_at: '2020')
    assert_equal ['Item 6'], titles(facets.results)
    facets = Item::DateFacets.new({})
    assert_equal [2020, Time.zone.now.year], facet(facets, :created_at).values
  end

  test "OR between values of a primitive list" do
    facets = Item::DateFacets.new(titles: 'Item 1,Item 3')
    assert_equal ['Item 1', 'Item 3'], titles(facets.results).sort
  end

  # Paths

  test "has_params?" do
    assert_not Item::Facets.new({}).has_params?
    assert Item::Facets.new(kinds: "#{kinds(:kind_1).id}").has_params?
  end

  test "path_for adds and removes a value" do
    kind_1 = kinds(:kind_1).id
    kind_2 = kinds(:kind_2).id
    facets = Item::Facets.new(kinds: "#{kind_1}", style: "#{styles(:style_1).id}")
    kinds_facet = facet(facets, :kinds)
    assert_includes facets.path_for(kinds_facet, kind_2), "facets[kinds]=#{kind_1},#{kind_2}"
    assert_not_includes facets.path_for(kinds_facet, kind_1), 'facets[kinds]'
    assert_includes facets.path_for(kinds_facet, kind_1), "facets[style]=#{styles(:style_1).id}"
  end

  # Trees

  test "tree shows root values, then the children of the selected value" do
    blues = categories(:category_1)
    delta = Category.create!(title: 'Delta blues', parent: blues)
    chicago = Category.create!(title: 'Chicago blues', parent: blues)
    facets = Item::TreeFacets.new({})
    assert_equal ['Category 1', 'Category 2', 'Category 3'], titles(facet(facets, :categories).values).sort
    facets = Item::TreeFacets.new(categories: "#{blues.id}")
    tree = facet(facets, :categories)
    assert_equal [chicago, delta], tree.values.to_a
    assert_equal blues, tree.selected_object
  end

  test "tree children_scope can return an Array" do
    blues = categories(:category_1)
    delta = Category.create!(title: 'Delta blues', parent: blues)
    chicago = Category.create!(title: 'Chicago blues', parent: blues)
    facets = Item::ArrayTreeFacets.new(categories: "#{blues.id}")
    assert_equal [delta, chicago], facet(facets, :categories).values
    assert_includes ApplicationController.render(partial: 'faceted_search/facets', locals: { facets: facets }), 'Delta blues'
  end

  test "tree selected object and values are loaded once" do
    facets = Item::TreeFacets.new(categories: "#{categories(:category_1).id}")
    tree = facet(facets, :categories)
    tree.selected_object
    tree.values.to_a
    assert_equal 0, count_queries { 3.times { tree.selected_object; tree.values.to_a } }
  end

  test "full tree lists children having results under their parent" do
    blues = categories(:category_1)
    delta = Category.create!(title: 'Delta blues', parent: blues)
    Category.create!(title: 'Chicago blues', parent: blues)
    items(:item_1).categories << delta
    facets = Item::Facets.new({})
    full_tree = facet(facets, :categories)
    # Chicago blues has no item
    assert_equal [delta], full_tree.values_with_parent(blues.id)
    assert_includes titles(full_tree.values_with_parent(nil)), 'Category 1'
    assert_includes render_facets(facets), 'Delta blues'
  end

  test "full tree values are loaded once" do
    facets = Item::Facets.new({})
    full_tree = facet(facets, :categories)
    full_tree.values.to_a
    assert_equal 0, count_queries { full_tree.values_with_parent(nil); full_tree.values_with_parent(1) }
  end
end
