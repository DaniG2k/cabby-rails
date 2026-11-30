require "rubocop"
require "rubocop/rspec/expect_offense"
require "cabby/rails/rubocop"

# Runs one of the gem's cops on source annotated as in RuboCop's own specs: a line of `^`
# under the code it flags, followed by the message.
module CopHelpers
  Annotated = RuboCop::RSpec::ExpectOffense::AnnotatedSource

  def assert_offense(annotated_source)
    expected = Annotated.parse(annotated_source)
    actual = expected.with_offense_annotations(offenses(expected.plain_source))

    assert_equal expected.to_s, actual.to_s
  end

  def assert_no_offenses(source)
    assert_empty offenses(source).map(&:message)
  end

  private

  def offenses(source)
    config = RuboCop::ConfigLoader.default_configuration
    processed = RuboCop::ProcessedSource.new(source, 3.2, "app/channels/example_channel.rb")
    processed.config = config
    processed.registry = RuboCop::Cop::Registry.new([cop_class])
    RuboCop::Cop::Commissioner.new([cop_class.new(config)], raise_error: true).investigate(processed).offenses
  end

  def cop_class = self.class::COP
end
