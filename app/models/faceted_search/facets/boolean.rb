module FacetedSearch
  class Facets::Boolean < Facets::Default

    def selected?
      params == "true"
    end

    def selected_values_count
      selected? ? 1 : 0
    end

    def selectable?
      selected? || facets.can_select_more?
    end

    def add_scope(scope)
      selected? ? scope.where(name => true)
                : scope
    end

  end
end