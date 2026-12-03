import { serve } from "https://deno.land/std@0.168.0/http/server.ts"
import { createClient } from "https://esm.sh/@supabase/supabase-js@2"
import { HmacSha256 } from "https://deno.land/std@0.160.0/hash/sha256.ts";

const RAZORPAY_KEY_SECRET = Deno.env.get('RAZORPAY_KEY_SECRET')

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
}

function timingSafeEqualString(a: string, b: string): boolean {
  if (a.length !== b.length) return false
  let mismatch = 0
  for (let i = 0; i < a.length; i++) {
    mismatch |= a.charCodeAt(i) ^ b.charCodeAt(i)
  }
  return mismatch === 0
}

serve(async (req) => {
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders })
  }

  try {
    if (!RAZORPAY_KEY_SECRET) {
      return new Response(
        JSON.stringify({ error: 'Razorpay verification secret is not configured on the server' }),
        { headers: { ...corsHeaders, 'Content-Type': 'application/json' }, status: 500 }
      )
    }

    const authHeader = req.headers.get('Authorization')
    if (!authHeader) {
      throw new Error('Unauthorized')
    }

    const supabaseClient = createClient(
      Deno.env.get('SUPABASE_URL') ?? '',
      Deno.env.get('SUPABASE_ANON_KEY') ?? '',
      { global: { headers: { Authorization: authHeader } } }
    )

    // Privileged client: ONLY used for mark_payment_verified, and only after the user is authenticated,
    // owns the payment (RLS-scoped select below) and the HMAC signature has been checked.
    // (mark_payment_verified is revoked from anon/authenticated by 013_secure_mark_payment_verified_DRAFT.sql.)
    const supabaseAdmin = createClient(
      Deno.env.get('SUPABASE_URL') ?? '',
      Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? ''
    )

    const { data: { user }, error: authError } = await supabaseClient.auth.getUser()
    if (authError || !user) throw new Error('Unauthorized')

    const { razorpay_order_id, razorpay_payment_id, razorpay_signature, order_id } = await req.json()

    if (!razorpay_order_id || !razorpay_payment_id || !razorpay_signature || !order_id) {
      throw new Error('Missing verification parameters')
    }

    // 1. Fetch the stored Razorpay Order ID to ensure client didn't spoof it
    const { data: payment, error: payError } = await supabaseClient
      .from('payments')
      .select('razorpay_order_id, status')
      .eq('order_id', order_id)
      .single()

    if (payError || !payment) throw new Error('Order not found')
    if (payment.razorpay_order_id !== razorpay_order_id) throw new Error('Razorpay Order ID mismatch')

    // 2. Verify Signature (constant-time comparison)
    const expectedSignature = new HmacSha256(RAZORPAY_KEY_SECRET)
      .update(`${razorpay_order_id}|${razorpay_payment_id}`)
      .toString();

    if (!timingSafeEqualString(expectedSignature.toLowerCase(), String(razorpay_signature).toLowerCase())) {
      // Mark payment as FAILED if signature is invalid
      await supabaseAdmin.rpc('mark_payment_verified', {
        p_order_id: order_id,
        p_razorpay_payment_id: razorpay_payment_id,
        p_razorpay_signature: razorpay_signature,
        p_status: 'FAILED'
      })
      throw new Error('Invalid payment signature')
    }

    // 3. Mark as PAID (Idempotent)
    const { error: rpcError } = await supabaseAdmin.rpc('mark_payment_verified', {
      p_order_id: order_id,
      p_razorpay_payment_id: razorpay_payment_id,
      p_razorpay_signature: razorpay_signature,
      p_status: 'PAID'
    })

    if (rpcError) throw rpcError

    return new Response(
      JSON.stringify({ success: true, message: 'Payment verified' }),
      { headers: { ...corsHeaders, 'Content-Type': 'application/json' } }
    )
  } catch (error) {
    const message = error instanceof Error ? error.message : 'Payment verification failed'
    return new Response(JSON.stringify({ error: message }), {
      headers: { ...corsHeaders, 'Content-Type': 'application/json' },
      status: 400,
    })
  }
})
