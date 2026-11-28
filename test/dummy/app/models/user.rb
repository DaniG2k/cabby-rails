# A record without a database: GlobalID only needs `find` and `id`.
class User
  include GlobalID::Identification

  NAMES = { 1 => "alice", 2 => "bob" }.freeze

  @finds = 0
  class << self
    attr_accessor :finds

    def find(id)
      id = Integer(id)
      raise ArgumentError, "no user #{id}" unless NAMES.key?(id)

      self.finds += 1
      new(id)
    end

    def find_by_id(id)
      find(id) if id && NAMES.key?(Integer(id, exception: false))
    end
  end

  attr_reader :id

  def initialize(id)
    @id = id
  end

  def name = NAMES.fetch(id)

  def ==(other) = other.is_a?(User) && other.id == id
  alias eql? ==

  def hash = id.hash
end
