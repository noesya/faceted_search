module FacetedSearch
  class Facets
    attr_reader :list, :params, :model

    # Facets filter with semi-joins (WHERE id IN (subquery)), so results are not
    # multiplied and do not need a DISTINCT.
    # Set to true to get the DISTINCT back, for instance if a custom facet
    # still adds a JOIN that multiplies the rows.
    # Can be set globally (FacetedSearch::Facets.distinct_results = true)
    # or for one facets class (Item::Facets.distinct_results = true).
    class_attribute :distinct_results, instance_writer: false, default: false

    # Maximum number of values selected at once, all facets together
    # (text facets are not counted).
    # Beyond that, the combination makes no sense for a human: robots follow the
    # links of the facets and crawl every combination, each running several queries.
    # When it is reached, the partials do not link to more values (selected values
    # can still be unselected).
    # Can be set globally (FacetedSearch::Facets.max_selected_values = 5)
    # or for one facets class (Item::Facets.max_selected_values = 20).
    # Set to nil to remove the limit.
    class_attribute :max_selected_values, instance_writer: false, default: 10

    # Number of values in raw facets params, without building the facets,
    # for instance in a Rack::Attack blocklist.
    # Values are separated by commas: give the params of the text facets in except,
    # a search with commas is not a list.
    def self.selected_values_count(params, except: [])
      return 0 unless params.respond_to?(:each_pair)
      except = except.map(&:to_s)
      params.each_pair.sum do |name, value|
        next 0 if name.to_s.in?(except)
        value.to_s.split(',').count(&:present?)
      end
    end

    def self.too_many_selected_values?(params, except: [])
      max_selected_values.present? &&
        selected_values_count(params, except: except) > max_selected_values
    end

    def initialize(params)
      if params.is_a? ActionController::Parameters
        @params = params.to_unsafe_hash
      elsif params.is_a? Hash
        @params = params
      else
        @params = {}
      end
      @params = @params.symbolize_keys
      @list = []
    end

    def path
      '?facets'
    end

    def path_for(facet, value)
      if facet.path_pattern?
        p = "#{facet.path_pattern.call(value)}#{path}"
        list.each do |current_facet|
          p += current_facet.path if current_facet != facet
        end
      else
        p = path
        list.each do |current_facet|
          next if current_facet.path_pattern?
          p += current_facet == facet ? current_facet.path_for(value)
                                      : current_facet.path
        end
      end
      p
    end

    def results
      @results ||= results_except []
    end

    def results_except(*facet_param_names)
      scope = @model
      list.each do |facet|
        next if facet_param_names.include?(facet.param_name) || facet.ignore_scope?
        scope = facet.add_scope(scope)
      end
      distinct_results ? scope.distinct
                       : scope.all
    end

    # Number of values selected in all the facets (text facets are not counted)
    def selected_values_count
      list.sum(&:selected_values_count)
    end

    def can_select_more?
      max_selected_values.nil? || selected_values_count < max_selected_values
    end

    # Requests beyond the limit do not come from the links of the partials:
    # the application can refuse them (head :bad_request).
    def too_many_selected_values?
      max_selected_values.present? && selected_values_count > max_selected_values
    end

    def model_table_name
      @model.table_name
    end

    def has_params?
      any = false
      list.each do |facet|
        next if facet.hide_in_selected?
        any = true if facet.params.present?
      end
      any
    end

    protected

    def filter_with_text(value, options = {})
      add_facet Text, value, options
    end

    def filter_with_date(value, options = {})
      add_facet FacetedSearch::Facets::Date, value, options
    end

    def filter_with_list(value, options = {})
      add_facet List, value, options
    end

    def filter_with_primitive_list(value, options = {})
      add_facet PrimitiveList, value, options
    end

    def filter_with_checkboxes(value, options = {})
      add_facet Checkboxes, value, options
    end

    def filter_with_tree(value, options = {})
      add_facet Tree, value, options
    end

    def filter_with_full_tree(value, options = {})
      add_facet FullTree, value, options
    end

    def filter_with_range(value, options = {})
      add_facet Range, value, options
    end

    def filter_with_boolean(value, options = {})
      add_facet Boolean, value, options
    end

    def params_for(value, options)
      param_name = (options[:param_name] || value).to_sym
      @params[param_name] if @params.has_key? param_name
    end

    def add_facet(kind, value, options)
      @list << kind.new(value, params_for(value, options), self, options)
    end
  end
end
