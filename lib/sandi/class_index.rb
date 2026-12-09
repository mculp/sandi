# frozen_string_literal: true

require "prism"

module Sandi
  # Index of class definitions across parsed files, tracking enclosing namespaces so superclasses and classes under test
  # can be resolved to their source snippets.
  class ClassIndex
    Entry = Data.define(:file, :node, :full_name, :short_name, :namespace, :code)

    # Walks one file's AST and collects every class definition with its enclosing namespace.
    class Collector < Prism::Visitor
      attr_reader :entries

      def initialize(source)
        super()
        @source, @namespace, @entries = source, [], []
      end

      def visit_module_node(node) = nested(node.constant_path.slice) { super }

      def visit_class_node(node)
        record(node)
        nested(node.constant_path.slice) { super }
      end

      private

      def record(node)
        name = node.constant_path.slice
        full = (@namespace + [name]).join("::").delete_prefix("::")
        @entries << Entry.new(@source.file, node, full, full.split("::").last, @namespace.dup, @source.snippet(node))
      end

      def nested(name)
        @namespace.push(name)
        yield
      ensure
        @namespace.pop
      end
    end

    def initialize(sources) = @entries = sources.flat_map { |source| collect(source) }

    attr_reader :entries

    def lookup(name, namespace: [], prefer_outside: nil)
      return nil if name.to_s.empty?
      exact_match(name, namespace, prefer_outside) || short_match(name, prefer_outside)
    end

    def resolve(name, namespace: [], prefer_outside: nil)
      lookup(name, namespace: namespace, prefer_outside: prefer_outside)&.code
    end

    private

    def collect(source) = Collector.new(source).tap { |visitor| visitor.visit(source.root) }.entries

    def exact_match(name, namespace, prefer_outside)
      candidates(name, namespace).each do |target|
        found = pick(@entries.select { |entry| entry.full_name == target }, prefer_outside)
        return found if found
      end
      nil
    end

    def candidates(name, namespace)
      return [name.delete_prefix("::")] if name.start_with?("::")
      namespace.size.downto(0).map { |depth| [*namespace.first(depth), name].join("::") }
    end

    def short_match(name, prefer_outside)
      short = name.split("::").last
      pick(@entries.select { |entry| entry.short_name == short }, prefer_outside)
    end

    def pick(matches, prefer_outside)
      return matches.first unless prefer_outside
      matches.find { |entry| entry.file != prefer_outside } || matches.first
    end
  end
end
