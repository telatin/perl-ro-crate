package RO::Crate::Entity;
use v5.14;
use strict;
use warnings;
use Moo;
use Scalar::Util qw(blessed weaken);
use RO::Crate::Util qw(as_array make_ref ref_to_id);

our $VERSION = '0.01';

# ---------------------------------------------------------------------------
# An entity is a node in the flattened RO-Crate @graph. The raw JSON-LD hash
# (including @id and @type) is the single source of truth, so any property we
# do not model explicitly survives a read -> modify -> write round trip.
# ---------------------------------------------------------------------------

has properties => (
    is      => 'ro',
    default => sub { {} },
);

has crate => (
    is       => 'rw',
    weak_ref => 1,
    required => 0,
);

sub BUILDARGS {
    my ($class, @args) = @_;
    my %args = (@args == 1 && ref $args[0] eq 'HASH') ? %{ $args[0] } : @args;

    my $props = delete $args{properties};
    $props = { %{ $props || {} } };   # shallow copy so callers keep their hash

    if (defined(my $id = delete $args{id}))   { $props->{'@id'}   = $id }
    if (exists $args{type})                   { $props->{'@type'} = delete $args{type} }

    my $crate = delete $args{crate};

    # Any remaining named args are treated as JSON-LD properties.
    $props->{$_} = $args{$_} for keys %args;

    $props->{'@id'} = '#' . _gen_id() unless defined $props->{'@id'};

    return {
        properties => $props,
        (defined $crate ? (crate => $crate) : ()),
    };
}

my $counter = 0;
sub _gen_id { return sprintf('%s-%d', time, ++$counter) }

# --- identity -------------------------------------------------------------

sub id {
    my ($self, $new) = @_;
    if (@_ > 1) { $self->properties->{'@id'} = $new; return $self }
    return $self->properties->{'@id'};
}

# @type as a list (always), regardless of scalar/array storage.
sub types {
    my ($self) = @_;
    return as_array($self->properties->{'@type'});
}

sub type {
    my ($self, $new) = @_;
    if (@_ > 1) { $self->properties->{'@type'} = $new; return $self }
    return $self->properties->{'@type'};
}

sub has_type {
    my ($self, $want) = @_;
    return scalar grep { $_ eq $want } $self->types;
}

# --- generic property access ---------------------------------------------

sub get {
    my ($self, $key) = @_;
    return $self->properties->{$key};
}

sub has_property {
    my ($self, $key) = @_;
    return exists $self->properties->{$key};
}

sub set {
    my ($self, $key, $value) = @_;
    $self->properties->{$key} = $value;
    return $self;
}

# Set only if currently absent; returns the entity for chaining.
sub set_default {
    my ($self, $key, $value) = @_;
    $self->properties->{$key} = $value
        unless exists $self->properties->{$key} && defined $self->properties->{$key};
    return $self;
}

sub delete_property {
    my ($self, $key) = @_;
    return delete $self->properties->{$key};
}

sub keys {
    my ($self) = @_;
    return sort keys %{ $self->properties };
}

# Append a value to a (possibly scalar / absent) property, making it a list.
sub append {
    my ($self, $key, @values) = @_;
    my $cur = $self->properties->{$key};
    my $was_array = ref $cur eq 'ARRAY';
    my @list = defined $cur ? as_array($cur) : ();
    push @list, @values;
    # Stay an array if we already were one (e.g. hasPart => []), or if more
    # than one value now; a lone new value on an absent property stays scalar,
    # which is the idiomatic JSON-LD shape.
    $self->properties->{$key} = ($was_array || @list > 1) ? [@list] : $list[0];
    return $self;
}

# --- typed linking --------------------------------------------------------
# Link this entity to another via a property, storing a {"@id"=>...} node.
# $target may be an Entity, a {"@id"=>...} hash, or a bare id string.
sub link {
    my ($self, $property, $target, %opt) = @_;
    my $ref = make_ref($target);
    return $self unless defined $ref;
    if ($opt{multi}) { $self->append($property, $ref) }
    else             { $self->set($property, $ref) }
    return $self;
}

# Resolve a reference-valued property to Entity object(s), via the crate.
sub resolve {
    my ($self, $property) = @_;
    my $crate = $self->crate or return ();
    my @out;
    for my $v (as_array($self->properties->{$property})) {
        my $id = ref_to_id($v);
        next unless defined $id;
        my $e = $crate->get_entity($id);
        push @out, $e if $e;
    }
    return wantarray ? @out : $out[0];
}

# What we hand to the serializer.
sub as_jsonld { return $_[0]->properties }

1;

__END__

=head1 NAME

RO::Crate::Entity - a node in an RO-Crate metadata graph

=head1 SYNOPSIS

    my $e = RO::Crate::Entity->new(
        id   => 'reads/sample.fastq.gz',
        type => 'File',
        name => 'Sample reads',
    );
    $e->set(encodingFormat => 'application/gzip');
    $e->link(author => $person, multi => 1);

=head1 DESCRIPTION

An entity wraps the raw JSON-LD node hash. That hash is the single source of
truth, so properties this class does not model explicitly are preserved across
a read/modify/write cycle. C<@id> and C<@type> live in the hash alongside every
other property.

=head1 METHODS

=over 4

=item id, type, types, has_type

Identity and type accessors. C<types> always returns a list.

=item get, set, set_default, has_property, delete_property, append, keys

Generic property access. C<append> coerces a scalar/absent value into a list.

=item link($property, $target, multi => 0|1)

Store a C<{"@id"=>...}> reference to another entity.

=item resolve($property)

Follow reference-valued properties back to L<RO::Crate::Entity> objects (needs
an owning crate).

=back

=cut
