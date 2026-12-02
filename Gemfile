source 'https://rubygems.org'
git_source(:github) { |repo| "https://github.com/#{repo}.git" }

# Declare your gem's dependencies in faceted_search.gemspec.
# Bundler will treat runtime dependencies like base dependencies, and
# development dependencies will be added by default to the :development group.
gemspec

# Declare any dependencies that are still in development here instead of in
# your gemspec. These might include edge Rails or gems from your path or
# Git. Remember to move these dependencies to your gemspec before releasing
# your gem to rubygems.org.

# To use a debugger
# gem 'byebug', group: [:development, :test]

# Rails 8.0 test runner is not compatible with Minitest 6
gem 'minitest', '< 6', group: :test

# Removed from Ruby default gems in 4.1, still required by Rails 8.0
gem 'tsort'

# Assets of the dummy app (test/dummy), to try the facets in a browser
group :development do
  gem 'sprockets-rails'
  gem 'dartsass-sprockets'
end
