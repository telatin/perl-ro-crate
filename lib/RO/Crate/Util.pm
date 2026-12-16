package RO::Crate::Util;
use v5.14;
use strict;
use warnings;
use POSIX qw(strftime);
use Exporter qw(import);

our $VERSION = '0.01';

our @EXPORT_OK = qw(
    as_array
    encode_id
    looks_like_uri
    is_data_ref
    today
    now_iso
    ref_to_id
    make_ref
);

# Normalise a JSON-LD value (scalar, hashref, arrayref) into a flat list.
sub as_array {
    my ($v) = @_;
    return ()            unless defined $v;
    return @$v           if ref $v eq 'ARRAY';
    return ($v);
}

# Percent-encode a path/string for use as an @id, preserving the characters
# that are legal (and meaningful) in a relative RO-Crate identifier.
sub encode_id {
    my ($id) = @_;
    return $id unless defined $id;
    utf8::encode($id) if utf8::is_utf8($id);
    $id =~ s{([^A-Za-z0-9\-._~/#:?=&%])}{sprintf '%%%02X', ord $1}ge;
    return $id;
}

# True when a string is an absolute URI (has a scheme) rather than a
# crate-relative path. Same-document fragments ("#foo") are *not* external.
sub looks_like_uri {
    my ($s) = @_;
    return 0 unless defined $s && !ref $s;
    return 1 if $s =~ m{\A[A-Za-z][A-Za-z0-9+.\-]*:};   # scheme:
    return 0;
}

# A reference we expect to resolve to a local data entity / file on disk:
# not an absolute URI, not a bare fragment.
sub is_data_ref {
    my ($s) = @_;
    return 0 unless defined $s && !ref $s;
    return 0 if $s =~ /\A#/;
    return 0 if looks_like_uri($s);
    return 1;
}

sub today  { strftime('%Y-%m-%d', gmtime) }
sub now_iso { strftime('%Y-%m-%dT%H:%M:%SZ', gmtime) }

# Extract the @id from a reference node ({"@id"=>...}), an Entity, or a string.
sub ref_to_id {
    my ($x) = @_;
    return undef unless defined $x;
    if (ref $x && Scalar::Util::blessed($x) && $x->can('id')) { return $x->id }
    if (ref $x eq 'HASH')  { return $x->{'@id'} }
    return $x;   # plain string
}

# Build a reference node {"@id"=>...} from an Entity, hashref, or string.
sub make_ref {
    my ($x) = @_;
    my $id = ref_to_id($x);
    return defined $id ? { '@id' => $id } : undef;
}

require Scalar::Util;

1;

__END__

=head1 NAME

RO::Crate::Util - internal helpers for RO::Crate

=head1 DESCRIPTION

Small, dependency-free utility functions used across the distribution.
Not part of the public API; subject to change.

=cut
