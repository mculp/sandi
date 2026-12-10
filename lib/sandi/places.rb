# frozen_string_literal: true

require_relative "classes"
require_relative "comments"
require_relative "methods"
require_relative "modules"
require_relative "source"
require_relative "subclasses"
require_relative "tests"
require_relative "trailing_comments"

module Sandi
  # The places in the files RuboCop inspected that a guideline can be asked about, by the kind of place it reads:
  # comments, trailing comments, methods, classes, subclasses, modules or tests. Files are parsed once, only when asked.
  class Places
    FINDERS = {
      "comment" => Comments,
      "trailing comment" => TrailingComments,
      "method" => Methods,
      "class" => Classes,
      "subclass" => Subclasses,
      "module" => Modules,
      "test" => Tests
    }.freeze

    def initialize(paths, root:)
      @paths, @root, @found = paths, root, {}
    end

    def of(about) = found[about] ||= FINDERS.fetch(about).in(sources)
    def sources = @sources ||= paths.map { |path| read_source(path) }

    private

    attr_reader :paths, :root, :found

    def read_source(path) = Source.read(path, root: root)
  end
end
