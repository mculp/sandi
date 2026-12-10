# frozen_string_literal: true

require_relative "class_index"

module Sandi
  # The subclasses whose superclass is defined in the project's inspected files, each paired with its superclass source.
  class Subclasses
    Subclass = Data.define(:file, :line, :column, :code, :superclass) do
      def state = {"class" => code, "superclass" => superclass}
      def first_line = code[/.*/].strip
    end

    def self.in(sources) = new(sources).to_a

    def initialize(sources, index: ClassIndex.new(sources)) = @index = index

    def to_a = index.entries.filter_map { |entry| place(entry) }

    private

    attr_reader :index

    def place(entry)
      name = entry.superclass_name
      return unless name
      parent = index.resolve(name, namespace: entry.namespace)
      Subclass.new(entry.file, entry.line, entry.column, entry.code, parent) if parent
    end
  end
end
