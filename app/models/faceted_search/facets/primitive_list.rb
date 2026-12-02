module FacetedSearch
  class Facets::PrimitiveList < Facets::DefaultList

    def source
      @source ||= begin
        if @options[:source].present?
          @options[:source].where("#{field} IS NOT NULL")
        else
          results = params_array.compact.blank? ? facets.results : facets.results_except(param_name)
          results.send(:all).where("#{field} IS NOT NULL")
        end
      end
    end

    def order
      @options[:order]&.to_sym || :asc
    end

    def field
      @options[:field]
    end

    def add_scope(scope)
      return scope if params_array.compact.blank?
      scope.where(
        "#{field} IN (?)",
        params_array.compact
      )
    end

    def values
      @values ||= begin
        # DISTINCT on the plucked column only, values are sorted below
        plucked = source.reorder(nil).distinct.pluck(field)
        values = (plucked.reject(&:blank?) | params_array.compact).sort
        order == :asc ? values : values.reverse
      end
    end
  end
end
