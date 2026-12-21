/// Kubernetes-style name rule shared by every name field: lower-case letters,
/// digits and '-', starting and ending with a letter or digit.
final RegExp dnsLabelPattern = RegExp(r'^[a-z0-9]([-a-z0-9]*[a-z0-9])?$');

bool isDnsLabel(String value) => dnsLabelPattern.hasMatch(value);
