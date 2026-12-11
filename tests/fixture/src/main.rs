// SPDX-License-Identifier: AGPL-3.0-only
fn main() {
    let mut buffer = itoa::Buffer::new();
    println!("ccdemo {}", buffer.format(42));
}
