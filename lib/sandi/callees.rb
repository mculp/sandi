# frozen_string_literal: true

require "prism"

module Sandi
  # The constants a script calls methods on as it runs. A method body runs when something calls it, so what is in
  # one belongs to its caller and not to the script that defines it.
  class Callees < Prism::Visitor
    # Where a script reads its arguments, parses them and touches files: not objects it builds.
    PLUMBING = %w[ARGV ENV OptionParser JSON File Dir Time].freeze

    def self.of(file, parser: Prism)
      visitor = new
      visitor.visit(parser.parse_file(file).value)
      visitor.names
    end

    def initialize
      @receivers = []
    end

    def names = receivers.uniq - PLUMBING

    def visit_call_node(node)
      record_receiver(node.receiver)
      visit_child_nodes(node)
    end

    def visit_def_node(_node) = nil

    private

    attr_reader :receivers

    def record_receiver(receiver) = (receivers << receiver.slice if constant?(receiver))
    def constant?(node) = node.is_a?(Prism::ConstantReadNode) || node.is_a?(Prism::ConstantPathNode)
  end
end
