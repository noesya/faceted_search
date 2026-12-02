require 'test_helper'

# Facets with two filters on the same habtm association (like several criteria
# stored in the same table): they must combine without table aliases.
class Item::DoubleKindsFacets < FacetedSearch::Facets
  def initialize(params)
    super
    @model = Item.all
    filter_with_list :kinds, habtm: true
    filter_with_list :kinds, habtm: true, param_name: :other_kinds
  end
end

# Facets with an ordered model, as most applications do
class Item::OrderedFacets < FacetedSearch::Facets
  def initialize(params)
    super
    @model = Item.order(:title)
    filter_with_checkboxes :kinds, habtm: true
    filter_with_list :style
  end
end

class Item::PrimitiveFacets < FacetedSearch::Facets
  def initialize(params)
    super
    @model = Item.order(:created_at)
    filter_with_checkboxes :kinds, habtm: true
    filter_with_primitive_list :titles, field: 'items.title'
    filter_with_date :created_at
  end
end

class FacetedSearch::SemiJoinsTest < ActiveSupport::TestCase
  def facet(facets, param_name)
    facets.list.detect { |f| f.param_name == param_name }
  end

  def values_titles(facets, param_name)
    facet(facets, param_name).values.map(&:title).sort
  end

  def results_titles(facets)
    facets.results.map(&:title)
  end

  def capture_sql
    queries = []
    callback = ->(*, payload) { queries << payload[:sql] unless payload[:name] == 'SCHEMA' }
    ActiveSupport::Notifications.subscribed(callback, 'sql.active_record') { yield }
    queries
  end

  # Results

  test "OR between values of the same habtm facet, without duplicates" do
    # item_4 has kind_1 and kind_3: a JOIN would return it twice
    facets = Item::Facets.new(kinds: "#{kinds(:kind_1).id},#{kinds(:kind_3).id}")
    assert_equal ['Item 4', 'Item 5'], results_titles(facets).sort
    assert_equal 2, facets.results.count
    assert_equal 2, facets.results.to_a.length
  end

  test "AND between two habtm facets on different tables" do
    facets = Item::Facets.new(
      kinds: "#{kinds(:kind_1).id},#{kinds(:kind_2).id}",
      products: 'Product 1'
    )
    assert_equal ['Item 1', 'Item 5'], results_titles(facets).sort
    assert_equal 2, facets.results.count
  end

  test "AND between two habtm facets on the same table" do
    facets = Item::DoubleKindsFacets.new(
      kinds: "#{kinds(:kind_1).id}",
      other_kinds: "#{kinds(:kind_3).id}"
    )
    assert_equal ['Item 4'], results_titles(facets)
    assert_equal 1, facets.results.count
  end

  test "AND and OR between two habtm facets on the same table" do
    facets = Item::DoubleKindsFacets.new(
      kinds: "#{kinds(:kind_1).id}",
      other_kinds: "#{kinds(:kind_2).id},#{kinds(:kind_3).id}"
    )
    assert_equal ['Item 4'], results_titles(facets)
    facets = Item::DoubleKindsFacets.new(
      kinds: "#{kinds(:kind_1).id},#{kinds(:kind_2).id}",
      other_kinds: "#{kinds(:kind_2).id},#{kinds(:kind_3).id}"
    )
    assert_equal ['Item 1', 'Item 4'], results_titles(facets).sort
  end

  test "results keep the order of the model" do
    facets = Item::OrderedFacets.new(kinds: "#{kinds(:kind_1).id},#{kinds(:kind_2).id},#{kinds(:kind_3).id}")
    assert_equal ['Item 1', 'Item 4', 'Item 5'], results_titles(facets)
    assert_equal 3, facets.results.count
  end

  test "results and COUNT without DISTINCT" do
    facets = Item::Facets.new(
      kinds: "#{kinds(:kind_1).id},#{kinds(:kind_3).id}",
      categories: "#{categories(:category_2).id}",
      style: "#{styles(:style_2).id}"
    )
    refute_match(/DISTINCT/i, facets.results.to_sql)
    queries = capture_sql { assert_equal 0, facets.results.count }
    assert_equal 1, queries.length
    refute_match(/DISTINCT/i, queries.first)
    # Facets only add WHERE conditions with subqueries, never a JOIN on the results
    refute_match(/JOIN/i, facets.results.to_sql.split(' WHERE ').first)
  end

  test "distinct_results option restores the DISTINCT" do
    FacetedSearch::Facets.distinct_results = true
    facets = Item::Facets.new(kinds: "#{kinds(:kind_1).id},#{kinds(:kind_3).id}")
    assert_match(/DISTINCT/i, facets.results.to_sql)
    assert_equal 2, facets.results.count
    assert_equal ['Kind 1', 'Kind 2', 'Kind 3'], values_titles(facets, :kinds)
  ensure
    FacetedSearch::Facets.distinct_results = false
  end

  test "distinct_results option can be set per facets class" do
    Item::OrderedFacets.distinct_results = true
    assert_match(/DISTINCT/i, Item::OrderedFacets.new({}).results.to_sql)
    refute_match(/DISTINCT/i, Item::Facets.new({}).results.to_sql)
  ensure
    Item::OrderedFacets.distinct_results = false
  end

  # Values

  test "values without params" do
    facets = Item::Facets.new({})
    assert_equal ['Kind 1', 'Kind 2', 'Kind 3'], values_titles(facets, :kinds)
    assert_equal ['Product 1', 'Product 2', 'Product 3'], values_titles(facets, :products)
    assert_equal ['Category 1', 'Category 2', 'Category 3'], values_titles(facets, :categories)
    assert_equal ['Style 1', 'Style 2'], values_titles(facets, :style)
  end

  test "values with params" do
    facets = Item::Facets.new(kinds: "#{kinds(:kind_1).id}")
    # The facet itself ignores its own params
    assert_equal ['Kind 1', 'Kind 2', 'Kind 3'], values_titles(facets, :kinds)
    # Results are item_4 and item_5
    assert_equal ['Product 1', 'Product 2'], values_titles(facets, :products)
    assert_equal [], values_titles(facets, :categories)
    assert_equal ['Style 2'], values_titles(facets, :style)
  end

  test "values with a belongs_to facet selected" do
    facets = Item::Facets.new(style: "#{styles(:style_1).id}")
    assert_equal ['Style 1', 'Style 2'], values_titles(facets, :style)
    # Results are item_1 and item_2
    assert_equal ['Kind 2'], values_titles(facets, :kinds)
    assert_equal ['Product 1', 'Product 2', 'Product 3'], values_titles(facets, :products)
    assert_equal ['Category 1'], values_titles(facets, :categories)
  end

  test "values include selected values without results" do
    facets = Item::Facets.new(
      kinds: "#{kinds(:kind_3).id}",
      categories: "#{categories(:category_1).id}"
    )
    assert_equal 0, facets.results.count
    # Items with category_1: item_1 (kind_2)
    assert_equal ['Kind 2', 'Kind 3'], values_titles(facets, :kinds)
    # Items with kind_3: item_4 (no category)
    assert_equal ['Category 1'], values_titles(facets, :categories)
  end

  test "values on the same habtm table twice" do
    facets = Item::DoubleKindsFacets.new(
      kinds: "#{kinds(:kind_1).id}",
      other_kinds: "#{kinds(:kind_3).id}"
    )
    # Items with kind_3: item_4 (kind_1, kind_3)
    assert_equal ['Kind 1', 'Kind 3'], values_titles(facets, :kinds)
    # Items with kind_1: item_4 (kind_1, kind_3), item_5 (kind_1)
    assert_equal ['Kind 1', 'Kind 3'], values_titles(facets, :other_kinds)
  end

  test "values with an ordered model" do
    facets = Item::OrderedFacets.new(kinds: "#{kinds(:kind_1).id}")
    assert_equal ['Kind 1', 'Kind 2', 'Kind 3'], values_titles(facets, :kinds)
    assert_equal ['Style 2'], values_titles(facets, :style)
  end

  test "values are unique and computed without DISTINCT" do
    facets = Item::Facets.new(products: 'Product 1')
    kinds_facet = facet(facets, :kinds)
    sql = kinds_facet.values.to_sql
    refute_match(/DISTINCT/i, sql)
    # Results are item_1 (kind_2) and item_5 (kind_1)
    assert_equal ['Kind 1', 'Kind 2'], kinds_facet.values.map(&:title).sort
    products = facet(facets, :products).values.to_a
    assert_equal products.map(&:id).uniq.length, products.length
  end

  test "values of primitive lists and dates" do
    facets = Item::PrimitiveFacets.new(kinds: "#{kinds(:kind_1).id}")
    assert_equal ['Item 4', 'Item 5'], facet(facets, :titles).values
    assert_equal [Item.first.created_at.year], facet(facets, :created_at).values
    facets = Item::PrimitiveFacets.new(kinds: "#{kinds(:kind_1).id}", titles: 'Item 4')
    assert_equal ['Item 4'], results_titles(facets)
    assert_equal ['Kind 1', 'Kind 3'], values_titles(facets, :kinds)
  end

  # Views

  test "facets partial loads each facet values once" do
    facets = Item::Facets.new(kinds: "#{kinds(:kind_1).id}")
    html = nil
    queries = capture_sql do
      html = ApplicationController.render(partial: 'faceted_search/facets', locals: { facets: facets })
    end
    assert_includes html, 'Kind 3'
    assert_includes html, 'Product 2'
    assert_includes html, 'Style 2'
    # One query per facet listing values (full tree, list, checkboxes, list)
    assert_equal 4, queries.length, queries.join("\n")
  end
end
