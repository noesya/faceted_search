require 'test_helper'

class FacetedSearch::MaxSelectedValuesTest < ActiveSupport::TestCase
  teardown do
    Item::Facets.max_selected_values = FacetedSearch::Facets.max_selected_values
  end

  def render_facets(facets)
    ApplicationController.render(partial: 'faceted_search/facets', locals: { facets: facets })
  end

  def kind_ids(*names)
    names.map { |name| kinds(name).id }.join(',')
  end

  # Settings

  test "the limit is 10 by default" do
    assert_equal 10, FacetedSearch::Facets.max_selected_values
    assert_equal 10, Item::Facets.max_selected_values
  end

  test "the limit can be set for one facets class" do
    Item::Facets.max_selected_values = 3
    assert_equal 3, Item::Facets.max_selected_values
    assert_equal 10, FacetedSearch::Facets.max_selected_values
    assert_equal 10, Item::SourceFacets.max_selected_values
  end

  # Count

  test "values of all facets are counted, text facets are not" do
    facets = Item::Facets.new(title: 'a,b,c',
                              active: 'true',
                              products: 'Product 1,Product 2',
                              kinds: kind_ids(:kind_1, :kind_2, :kind_3))
    assert_equal 6, facets.selected_values_count
  end

  test "no params, no values" do
    assert_equal 0, Item::Facets.new({}).selected_values_count
    assert_equal 0, Item::Facets.new(active: 'false', products: ',').selected_values_count
  end

  test "values are counted in raw params" do
    params = { 'title' => 'a,b,c', 'products' => 'Product 1,Product 2', 'kinds' => '1,,2' }
    assert_equal 7, Item::Facets.selected_values_count(params)
    assert_equal 4, Item::Facets.selected_values_count(params, except: [:title])
    assert_equal 4, Item::Facets.selected_values_count(ActionController::Parameters.new(params), except: ['title'])
    assert_equal 0, Item::Facets.selected_values_count(nil)
    assert_equal 0, Item::Facets.selected_values_count('facets')
  end

  # Limit

  test "more values can be selected below the limit" do
    Item::Facets.max_selected_values = 3
    facets = Item::Facets.new(products: 'Product 1,Product 2')
    assert facets.can_select_more?
    refute facets.too_many_selected_values?
  end

  test "no more values can be selected at the limit" do
    Item::Facets.max_selected_values = 3
    facets = Item::Facets.new(active: 'true', products: 'Product 1,Product 2')
    refute facets.can_select_more?
    refute facets.too_many_selected_values?
  end

  test "too many values beyond the limit" do
    Item::Facets.max_selected_values = 3
    facets = Item::Facets.new(products: 'Product 1,Product 2', kinds: kind_ids(:kind_1, :kind_2))
    assert facets.too_many_selected_values?
    assert Item::Facets.too_many_selected_values?({ 'products' => 'Product 1,Product 2', 'kinds' => '1,2' })
    refute Item::Facets.too_many_selected_values?({ 'title' => 'a,b,c,d', 'kinds' => '1' }, except: [:title])
  end

  test "no limit with nil" do
    Item::Facets.max_selected_values = nil
    facets = Item::Facets.new(products: 'Product 1,Product 2,Product 3', kinds: kind_ids(:kind_1, :kind_2, :kind_3))
    assert facets.can_select_more?
    refute facets.too_many_selected_values?
    refute Item::Facets.too_many_selected_values?({ 'kinds' => (1..100).to_a.join(',') })
  end

  # Partials

  test "values are links below the limit" do
    html = render_facets(Item::Facets.new(products: 'Product 1'))
    refute_includes html, 'faceted__unselectable'
    refute_includes html, 'disabled'
  end

  test "at the limit, only selected values are links" do
    Item::Facets.max_selected_values = 2
    facets = Item::Facets.new(active: 'true', products: 'Product 1')
    html = render_facets(facets)
    # The selected value can be unselected
    assert_match %r{<a rel="nofollow" href="\?facets&amp;facets\[active\]=true">Product 1</a>}, html
    # Other values are not links anymore
    assert_match %r{<span class="faceted__unselectable text-muted">Product 2</span>}, html
    refute_match %r{>Product 2</a>}, html
    assert_match %r{<span class="faceted__unselectable text-muted">Style 1</span>}, html
    # Checkboxes of the values that can not be selected are disabled
    assert_match %r{<input\s+type="checkbox"\s+onclick="[^"]*kinds[^"]*"\s+disabled\s*/>}, html
    # The selected boolean can be unselected
    assert_match %r{<input\s+type="checkbox"\s+onclick="[^"]*"\s+checked\s*/>}, html
  end

  test "at the limit, an unselected boolean is disabled" do
    Item::Facets.max_selected_values = 1
    html = render_facets(Item::Facets.new(products: 'Product 1'))
    assert_match %r{<input\s+type="checkbox"\s+onclick="window.location.href='\?facets&amp;facets\[active\]=true[^"]*"\s+disabled\s*/>}, html
  end
end
