module FacetedSearch
  class Facets::DefaultList < Facets::Default

    def display_method
      @options[:display_method] ||= Proc.new { |object| object.to_s }
    end

    def find_by
      @options[:find_by] || :id
    end

    def source
      @options[:source] || name.to_s.singularize.titleize.constantize.send(:all)
    end

    # Adds a scope corresponding to this facet
    # to the scope sent as an argument
    # and return the modified scope.
    # habtm facets use a semi-join (WHERE id IN (subquery)) instead of a JOIN:
    # rows are not multiplied, so no DISTINCT is needed, and several facets
    # on the same association can be combined without table aliases.
    def add_scope(scope)
      return scope if params_array.blank?
      habtm?  ? scope.where(primary_key_of(scope) => ids_matching_params(scope))
              : scope.where(name => params_array)
    end

    # Show all values that have corresponding results with the current params,
    # and the selected values.
    # This is a semi-join (WHERE id IN (subquery)), without DISTINCT.
    # The relation is loaded once: any?, each and length do not run other queries.
    def values
      @values ||= begin
        values = source.all
        with_results = values_with_results(values)
        with_results = with_results.or(values.where(find_by => params_array)) if params_array.present?
        with_results.load
      end
    end

    def value_selected?(value)
      value.to_s.in? params_array
    end

    def selected_values_count
      params_array.count(&:present?)
    end

    # A selected value can always be unselected,
    # other values only while the limit of selected values is not reached
    def value_selectable?(value)
      value_selected?(value) || facets.can_select_more?
    end

    def path_for(value)
      value = value.to_s
      custom_params = params_array.dup
      value_selected?(value)  ? custom_params.delete(value)
                              : custom_params.push(value)
      path(custom_params.join(','))
    end

    protected

    def params_array
      @params_array ||= @params.to_s.split(',')
    end

    def habtm?
      @options[:habtm]
    end

    # Results to use for the values: the results without this facet
    def results_for_values
      params_array.blank? ? facets.results : facets.results_except(param_name)
    end

    # Ids of the model matching this facet's params
    # SELECT items.id FROM items INNER JOIN items_kinds ... INNER JOIN kinds ... WHERE kinds.id IN (...)
    def ids_matching_params(scope)
      model = scope.all.klass
      model.unscoped
           .joins(name)
           .where(name => { find_by => params_array })
           .select(model.arel_table[model.primary_key])
    end

    # Values (from the source) having results, with a semi-join
    def values_with_results(values)
      results = results_for_values.all
      model = results.klass
      # Ordering and custom selects can mess up the subquery, so we remove them
      results = results.unscope(:order, :select)
      reflection = model.reflect_on_association(name)
      if reflection&.belongs_to? && !reflection.polymorphic?
        # WHERE styles.id IN (SELECT items.style_id FROM items WHERE ...)
        # No join at all
        values.where(reflection.association_primary_key => results.select(model.arel_table[reflection.foreign_key]))
      else
        # WHERE kinds.id IN (
        #   SELECT kinds.id FROM kinds INNER JOIN items_kinds ... INNER JOIN items ...
        #   WHERE items.id IN (SELECT items.id FROM items WHERE ...)
        # )
        source_model = values.klass
        joined_table = facets.model_table_name.to_sym
        ids = source_model.unscoped
                          .joins(joined_table)
                          .where(joined_table => { model.primary_key => results.select(model.arel_table[model.primary_key]) })
                          .select(source_model.arel_table[source_model.primary_key])
        values.where(source_model.primary_key => ids)
      end
    end

    def primary_key_of(scope)
      scope.all.klass.primary_key
    end
  end
end
