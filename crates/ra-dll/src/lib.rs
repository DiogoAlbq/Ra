pub fn is_pe(bytes: &[u8]) -> bool {
    bytes.starts_with(b"MZ")
}
