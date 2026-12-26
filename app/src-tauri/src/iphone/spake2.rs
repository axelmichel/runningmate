//! SPAKE2 as implemented in AWS-LC (from BoringSSL, `spake25519.c`), which this app already links
//! for TLS. Both sides get the same key only when they used the same code and the same names; a
//! wrong code can be tried once per exchange and never offline.

use std::ptr::NonNull;

use aws_lc_sys as ffi;

use crate::error::{AppError, AppResult};

pub const MESSAGE_LEN: usize = ffi::SPAKE2_MAX_MSG_SIZE as usize;
pub const KEY_LEN: usize = ffi::SPAKE2_MAX_KEY_SIZE as usize;

pub type Message = [u8; MESSAGE_LEN];
pub type Key = [u8; KEY_LEN];

#[derive(Clone, Copy, PartialEq)]
pub enum Role {
    /// "Alice".
    #[cfg(test)]
    Iphone,
    /// "Bob".
    Mac,
}

/// One side of a single exchange, after its message was made.
pub struct Exchange(NonNull<ffi::SPAKE2_CTX>);

impl Drop for Exchange {
    fn drop(&mut self) {
        // SAFETY: created by `SPAKE2_CTX_new` and freed only here.
        unsafe { ffi::SPAKE2_CTX_free(self.0.as_ptr()) }
    }
}

fn failed() -> AppError {
    AppError::Invalid("the key exchange failed".into())
}

impl Exchange {
    /// Starts an exchange and returns the message for the other side.
    pub fn start(
        role: Role,
        my_name: &[u8],
        their_name: &[u8],
        code: &str,
    ) -> AppResult<(Self, Message)> {
        let role = match role {
            #[cfg(test)]
            Role::Iphone => ffi::spake2_role_t_spake2_role_alice,
            Role::Mac => ffi::spake2_role_t_spake2_role_bob,
        };
        // SAFETY: the pointers and lengths describe live slices, which are copied.
        let context = unsafe {
            ffi::SPAKE2_CTX_new(
                role,
                my_name.as_ptr(),
                my_name.len(),
                their_name.as_ptr(),
                their_name.len(),
            )
        };
        let exchange = Self(NonNull::new(context).ok_or_else(failed)?);
        let mut message = [0; MESSAGE_LEN];
        let mut len = 0;
        // SAFETY: the context is valid, at most `MESSAGE_LEN` bytes are written.
        let ok = unsafe {
            ffi::SPAKE2_generate_msg(
                exchange.0.as_ptr(),
                message.as_mut_ptr(),
                &mut len,
                MESSAGE_LEN,
                code.as_ptr(),
                code.len(),
            )
        };
        if ok != 1 || len != MESSAGE_LEN {
            return Err(failed());
        }
        Ok((exchange, message))
    }

    /// The shared key, from the other side's message. Fails when that is no valid message; a
    /// wrong code gives another key instead.
    pub fn finish(self, their_message: &Message) -> AppResult<Key> {
        let mut key = [0; KEY_LEN];
        let mut len = 0;
        // SAFETY: the context is valid and made its message; at most `KEY_LEN` bytes are written.
        let ok = unsafe {
            ffi::SPAKE2_process_msg(
                self.0.as_ptr(),
                key.as_mut_ptr(),
                &mut len,
                KEY_LEN,
                their_message.as_ptr(),
                their_message.len(),
            )
        };
        if ok != 1 || len != KEY_LEN {
            return Err(failed());
        }
        Ok(key)
    }
}
