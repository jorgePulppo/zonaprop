export type Json =
  | string
  | number
  | boolean
  | null
  | { [key: string]: Json | undefined }
  | Json[]

export type Database = {
  // Allows to automatically instantiate createClient with right options
  // instead of createClient<Database, { PostgrestVersion: 'XX' }>(URL, KEY)
  __InternalSupabase: {
    PostgrestVersion: "13.0.4"
  }
  public: {
    Tables: {
      agency_credentials: {
        Row: {
          additional_config: Json | null
          agency_name: string
          api_key_encrypted: string | null
          created_at: string
          created_by: string | null
          credential_type: string
          id: string
          is_active: boolean
          oauth_refresh_token_encrypted: string | null
          oauth_token_encrypted: string | null
          password_encrypted: string | null
          updated_at: string
          username: string | null
        }
        Insert: {
          additional_config?: Json | null
          agency_name: string
          api_key_encrypted?: string | null
          created_at?: string
          created_by?: string | null
          credential_type: string
          id?: string
          is_active?: boolean
          oauth_refresh_token_encrypted?: string | null
          oauth_token_encrypted?: string | null
          password_encrypted?: string | null
          updated_at?: string
          username?: string | null
        }
        Update: {
          additional_config?: Json | null
          agency_name?: string
          api_key_encrypted?: string | null
          created_at?: string
          created_by?: string | null
          credential_type?: string
          id?: string
          is_active?: boolean
          oauth_refresh_token_encrypted?: string | null
          oauth_token_encrypted?: string | null
          password_encrypted?: string | null
          updated_at?: string
          username?: string | null
        }
        Relationships: []
      }
      applications: {
        Row: {
          address: string | null
          character: string | null
          company_name: string | null
          contact_email: string | null
          contact_name: string | null
          contact_phone: string | null
          created_at: string
          cuit: string | null
          dni: string | null
          id: string
          ip: string | null
          legal_name: string | null
          legal_rep: string | null
          revenue_2022: number | null
          revenue_2023: number | null
          revenue_2024: number | null
          revenue_description: string | null
          status: string | null
        }
        Insert: {
          address?: string | null
          character?: string | null
          company_name?: string | null
          contact_email?: string | null
          contact_name?: string | null
          contact_phone?: string | null
          created_at?: string
          cuit?: string | null
          dni?: string | null
          id?: string
          ip?: string | null
          legal_name?: string | null
          legal_rep?: string | null
          revenue_2022?: number | null
          revenue_2023?: number | null
          revenue_2024?: number | null
          revenue_description?: string | null
          status?: string | null
        }
        Update: {
          address?: string | null
          character?: string | null
          company_name?: string | null
          contact_email?: string | null
          contact_name?: string | null
          contact_phone?: string | null
          created_at?: string
          cuit?: string | null
          dni?: string | null
          id?: string
          ip?: string | null
          legal_name?: string | null
          legal_rep?: string | null
          revenue_2022?: number | null
          revenue_2023?: number | null
          revenue_2024?: number | null
          revenue_description?: string | null
          status?: string | null
        }
        Relationships: []
      }
      calculator_inputs: {
        Row: {
          advisors: number
          id: string
          ip: string
          monthly_revenue: number
          total_properties: number
          updated_at: string
        }
        Insert: {
          advisors?: number
          id?: string
          ip: string
          monthly_revenue?: number
          total_properties?: number
          updated_at?: string
        }
        Update: {
          advisors?: number
          id?: string
          ip?: string
          monthly_revenue?: number
          total_properties?: number
          updated_at?: string
        }
        Relationships: []
      }
      participants: {
        Row: {
          created_at: string
          id: string
          name: string
        }
        Insert: {
          created_at?: string
          id?: string
          name: string
        }
        Update: {
          created_at?: string
          id?: string
          name?: string
        }
        Relationships: []
      }
      profiles: {
        Row: {
          created_at: string | null
          email: string | null
          id: string
          role: Database["public"]["Enums"]["user_role"] | null
          updated_at: string | null
          user_id: string
        }
        Insert: {
          created_at?: string | null
          email?: string | null
          id?: string
          role?: Database["public"]["Enums"]["user_role"] | null
          updated_at?: string | null
          user_id: string
        }
        Update: {
          created_at?: string | null
          email?: string | null
          id?: string
          role?: Database["public"]["Enums"]["user_role"] | null
          updated_at?: string | null
          user_id?: string
        }
        Relationships: []
      }
      properties: {
        Row: {
          address: string | null
          amenities: Json | null
          bathrooms: number | null
          bedrooms: number | null
          changes_detected: Json | null
          city: string | null
          contact_email: string | null
          contact_name: string | null
          contact_phone: string | null
          country: string | null
          covered_surface: number | null
          created_at: string
          currency: string | null
          description: string | null
          external_id: string
          features: Json | null
          garage: number | null
          id: string
          images: Json | null
          last_sync_at: string
          listing_url: string | null
          neighborhood: string | null
          operation_type: string | null
          postal_code: string | null
          price: number | null
          property_type: string | null
          province: string | null
          rooms: number | null
          suites: number | null
          sync_status: string
          title: string | null
          total_surface: number | null
          updated_at: string
        }
        Insert: {
          address?: string | null
          amenities?: Json | null
          bathrooms?: number | null
          bedrooms?: number | null
          changes_detected?: Json | null
          city?: string | null
          contact_email?: string | null
          contact_name?: string | null
          contact_phone?: string | null
          country?: string | null
          covered_surface?: number | null
          created_at?: string
          currency?: string | null
          description?: string | null
          external_id: string
          features?: Json | null
          garage?: number | null
          id?: string
          images?: Json | null
          last_sync_at?: string
          listing_url?: string | null
          neighborhood?: string | null
          operation_type?: string | null
          postal_code?: string | null
          price?: number | null
          property_type?: string | null
          province?: string | null
          rooms?: number | null
          suites?: number | null
          sync_status?: string
          title?: string | null
          total_surface?: number | null
          updated_at?: string
        }
        Update: {
          address?: string | null
          amenities?: Json | null
          bathrooms?: number | null
          bedrooms?: number | null
          changes_detected?: Json | null
          city?: string | null
          contact_email?: string | null
          contact_name?: string | null
          contact_phone?: string | null
          country?: string | null
          covered_surface?: number | null
          created_at?: string
          currency?: string | null
          description?: string | null
          external_id?: string
          features?: Json | null
          garage?: number | null
          id?: string
          images?: Json | null
          last_sync_at?: string
          listing_url?: string | null
          neighborhood?: string | null
          operation_type?: string | null
          postal_code?: string | null
          price?: number | null
          property_type?: string | null
          province?: string | null
          rooms?: number | null
          suites?: number | null
          sync_status?: string
          title?: string | null
          total_surface?: number | null
          updated_at?: string
        }
        Relationships: []
      }
      sync_logs: {
        Row: {
          created_at: string
          error_message: string | null
          id: string
          new_properties: number
          properties_with_changes: number
          status: string
          sync_duration_ms: number | null
          sync_timestamp: string
          total_properties_fetched: number
          updated_properties: number
        }
        Insert: {
          created_at?: string
          error_message?: string | null
          id?: string
          new_properties?: number
          properties_with_changes?: number
          status?: string
          sync_duration_ms?: number | null
          sync_timestamp?: string
          total_properties_fetched?: number
          updated_properties?: number
        }
        Update: {
          created_at?: string
          error_message?: string | null
          id?: string
          new_properties?: number
          properties_with_changes?: number
          status?: string
          sync_duration_ms?: number | null
          sync_timestamp?: string
          total_properties_fetched?: number
          updated_properties?: number
        }
        Relationships: []
      }
      unavailable_periods: {
        Row: {
          created_at: string
          from_date: string
          id: string
          participant_id: string
          to_date: string
        }
        Insert: {
          created_at?: string
          from_date: string
          id?: string
          participant_id: string
          to_date: string
        }
        Update: {
          created_at?: string
          from_date?: string
          id?: string
          participant_id?: string
          to_date?: string
        }
        Relationships: [
          {
            foreignKeyName: "unavailable_periods_participant_id_fkey"
            columns: ["participant_id"]
            isOneToOne: false
            referencedRelation: "participants"
            referencedColumns: ["id"]
          },
        ]
      }
    }
    Views: {
      public_properties: {
        Row: {
          address: string | null
          amenities: Json | null
          bathrooms: number | null
          bedrooms: number | null
          city: string | null
          country: string | null
          covered_surface: number | null
          created_at: string | null
          currency: string | null
          description: string | null
          external_id: string | null
          features: Json | null
          garage: number | null
          id: string | null
          images: Json | null
          listing_url: string | null
          neighborhood: string | null
          operation_type: string | null
          postal_code: string | null
          price: number | null
          property_type: string | null
          province: string | null
          rooms: number | null
          suites: number | null
          title: string | null
          total_surface: number | null
          updated_at: string | null
        }
        Insert: {
          address?: string | null
          amenities?: Json | null
          bathrooms?: number | null
          bedrooms?: number | null
          city?: string | null
          country?: string | null
          covered_surface?: number | null
          created_at?: string | null
          currency?: string | null
          description?: string | null
          external_id?: string | null
          features?: Json | null
          garage?: number | null
          id?: string | null
          images?: Json | null
          listing_url?: string | null
          neighborhood?: string | null
          operation_type?: string | null
          postal_code?: string | null
          price?: number | null
          property_type?: string | null
          province?: string | null
          rooms?: number | null
          suites?: number | null
          title?: string | null
          total_surface?: number | null
          updated_at?: string | null
        }
        Update: {
          address?: string | null
          amenities?: Json | null
          bathrooms?: number | null
          bedrooms?: number | null
          city?: string | null
          country?: string | null
          covered_surface?: number | null
          created_at?: string | null
          currency?: string | null
          description?: string | null
          external_id?: string | null
          features?: Json | null
          garage?: number | null
          id?: string | null
          images?: Json | null
          listing_url?: string | null
          neighborhood?: string | null
          operation_type?: string | null
          postal_code?: string | null
          price?: number | null
          property_type?: string | null
          province?: string | null
          rooms?: number | null
          suites?: number | null
          title?: string | null
          total_surface?: number | null
          updated_at?: string | null
        }
        Relationships: []
      }
    }
    Functions: {
      get_agency_credentials: {
        Args: { p_agency_name: string; p_credential_type?: string }
        Returns: {
          additional_config: Json
          agency_name: string
          api_key_encrypted: string
          credential_type: string
          id: string
          is_active: boolean
          oauth_refresh_token_encrypted: string
          oauth_token_encrypted: string
          password_encrypted: string
          username: string
        }[]
      }
      get_sync_schedule_status: {
        Args: Record<PropertyKey, never>
        Returns: {
          active: boolean
          command: string
          database: string
          jobid: number
          jobname: string
          nodename: string
          nodeport: number
          schedule: string
          username: string
        }[]
      }
      is_admin: {
        Args: { check_user_id?: string }
        Returns: boolean
      }
      list_agency_credentials: {
        Args: Record<PropertyKey, never>
        Returns: {
          additional_config: Json
          agency_name: string
          created_at: string
          credential_type: string
          has_api_key: boolean
          has_oauth_token: boolean
          has_password: boolean
          id: string
          is_active: boolean
          updated_at: string
          username: string
        }[]
      }
      owns_application: {
        Args: { app_id: string; user_ip?: string }
        Returns: boolean
      }
      upsert_agency_credentials: {
        Args: {
          p_additional_config?: Json
          p_agency_name: string
          p_api_key_encrypted?: string
          p_credential_type: string
          p_oauth_refresh_token_encrypted?: string
          p_oauth_token_encrypted?: string
          p_password_encrypted?: string
          p_username?: string
        }
        Returns: Json
      }
      zp_calculate_property_hash: {
        Args: { property_data: Json }
        Returns: string
      }
      zp_complete_task: {
        Args: {
          p_completed_subitems?: string[]
          p_task_id: string
          p_task_type: string
          p_zonaprop_url?: string
        }
        Returns: Json
      }
      zp_full_reset: {
        Args: Record<PropertyKey, never>
        Returns: Json
      }
      zp_generate_tasks: {
        Args: { p_run_id: string }
        Returns: Json
      }
      zp_get_latest_run_id: {
        Args: Record<PropertyKey, never>
        Returns: string
      }
      zp_get_reset_counts: {
        Args: Record<PropertyKey, never>
        Returns: Json
      }
      zp_get_task_stats: {
        Args: Record<PropertyKey, never>
        Returns: Json
      }
      zp_get_tasks: {
        Args: {
          p_city?: string
          p_search?: string
          p_status?: string
          p_type?: string
        }
        Returns: {
          created_at: string
          data_json: Json
          id: string
          metadata_json: Json
          portal_url: string
          priority_score: number
          property_address: string
          property_bathrooms: number
          property_city: string
          property_currency: string
          property_description: string
          property_id: string
          property_internal_id: string
          property_operation_type: string
          property_price: number
          property_suites: number
          property_surface: number
          property_title: string
          sla_deadline: string
          status: string
          type: string
          updated_at: string
        }[]
      }
      zp_get_tasks_with_details: {
        Args: {
          p_city?: string
          p_search?: string
          p_status?: string
          p_type?: string
        }
        Returns: {
          address_apartment: string
          address_floor: string
          address_is_rounded: boolean
          address_public_street: string
          address_street: string
          agent_email: string
          country: string
          created_at: string
          data_json: Json
          expenses: number
          expenses_included: boolean
          finished_at: string
          id: string
          images: Json
          metadata_json: Json
          neighborhood: string
          portal_url: string
          postal_code: string
          priority_score: number
          property_address: string
          property_bathrooms: number
          property_city: string
          property_condition: string
          property_currency: string
          property_description: string
          property_external_id: string
          property_id: string
          property_internal_id: string
          property_operation_type: string
          property_orientation: string
          property_parkings: number
          property_price: number
          property_roofed_surface: number
          property_semiroofed_surface: number
          property_spaces: number
          property_suites: number
          property_surface: number
          property_title: string
          property_toilettes: number
          property_unroofed_surface: number
          property_year_build: number
          province: string
          publish_on_portals: boolean
          pulppo_created_at: string
          pulppo_updated_at: string
          sla_deadline: string
          status: string
          status_last: string
          subitems: Json
          type: string
          updated_at: string
          video_fallback_available: boolean
          video_fallback_url: string
          videos: Json
          virtual_tour: string
          watermark_images: Json
        }[]
      }
      zp_lock_acquire: {
        Args: { p_force?: boolean; p_max_age_minutes?: number }
        Returns: Json
      }
      zp_lock_release: {
        Args: Record<PropertyKey, never>
        Returns: Json
      }
      zp_lock_status: {
        Args: Record<PropertyKey, never>
        Returns: Json
      }
      zp_mark_all_tasks_done: {
        Args: Record<PropertyKey, never>
        Returns: Json
      }
      zp_merge_staging_to_final: {
        Args: { p_run_id: string }
        Returns: {
          new_media: number
          new_properties: number
          processing_summary: Json
          total_processed: number
          unchanged_properties: number
          updated_properties: number
        }[]
      }
      zp_stage_media_insert: {
        Args: { p_rows: Json }
        Returns: number
      }
      zp_stage_properties_insert: {
        Args: { p_rows: Json }
        Returns: number
      }
      zp_sync_has_stage: {
        Args: Record<PropertyKey, never>
        Returns: boolean
      }
      zp_sync_lock_acquire: {
        Args: { p_locked_by?: string }
        Returns: Json
      }
      zp_sync_lock_release: {
        Args: Record<PropertyKey, never>
        Returns: Json
      }
      zp_sync_lock_status: {
        Args: Record<PropertyKey, never>
        Returns: Json
      }
      zp_update_task_status: {
        Args: { p_status: string; p_task_id: string }
        Returns: Json
      }
    }
    Enums: {
      user_role: "admin" | "user"
    }
    CompositeTypes: {
      [_ in never]: never
    }
  }
}

type DatabaseWithoutInternals = Omit<Database, "__InternalSupabase">

type DefaultSchema = DatabaseWithoutInternals[Extract<keyof Database, "public">]

export type Tables<
  DefaultSchemaTableNameOrOptions extends
    | keyof (DefaultSchema["Tables"] & DefaultSchema["Views"])
    | { schema: keyof DatabaseWithoutInternals },
  TableName extends DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof (DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"] &
        DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Views"])
    : never = never,
> = DefaultSchemaTableNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? (DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"] &
      DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Views"])[TableName] extends {
      Row: infer R
    }
    ? R
    : never
  : DefaultSchemaTableNameOrOptions extends keyof (DefaultSchema["Tables"] &
        DefaultSchema["Views"])
    ? (DefaultSchema["Tables"] &
        DefaultSchema["Views"])[DefaultSchemaTableNameOrOptions] extends {
        Row: infer R
      }
      ? R
      : never
    : never

export type TablesInsert<
  DefaultSchemaTableNameOrOptions extends
    | keyof DefaultSchema["Tables"]
    | { schema: keyof DatabaseWithoutInternals },
  TableName extends DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"]
    : never = never,
> = DefaultSchemaTableNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"][TableName] extends {
      Insert: infer I
    }
    ? I
    : never
  : DefaultSchemaTableNameOrOptions extends keyof DefaultSchema["Tables"]
    ? DefaultSchema["Tables"][DefaultSchemaTableNameOrOptions] extends {
        Insert: infer I
      }
      ? I
      : never
    : never

export type TablesUpdate<
  DefaultSchemaTableNameOrOptions extends
    | keyof DefaultSchema["Tables"]
    | { schema: keyof DatabaseWithoutInternals },
  TableName extends DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"]
    : never = never,
> = DefaultSchemaTableNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"][TableName] extends {
      Update: infer U
    }
    ? U
    : never
  : DefaultSchemaTableNameOrOptions extends keyof DefaultSchema["Tables"]
    ? DefaultSchema["Tables"][DefaultSchemaTableNameOrOptions] extends {
        Update: infer U
      }
      ? U
      : never
    : never

export type Enums<
  DefaultSchemaEnumNameOrOptions extends
    | keyof DefaultSchema["Enums"]
    | { schema: keyof DatabaseWithoutInternals },
  EnumName extends DefaultSchemaEnumNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaEnumNameOrOptions["schema"]]["Enums"]
    : never = never,
> = DefaultSchemaEnumNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? DatabaseWithoutInternals[DefaultSchemaEnumNameOrOptions["schema"]]["Enums"][EnumName]
  : DefaultSchemaEnumNameOrOptions extends keyof DefaultSchema["Enums"]
    ? DefaultSchema["Enums"][DefaultSchemaEnumNameOrOptions]
    : never

export type CompositeTypes<
  PublicCompositeTypeNameOrOptions extends
    | keyof DefaultSchema["CompositeTypes"]
    | { schema: keyof DatabaseWithoutInternals },
  CompositeTypeName extends PublicCompositeTypeNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[PublicCompositeTypeNameOrOptions["schema"]]["CompositeTypes"]
    : never = never,
> = PublicCompositeTypeNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? DatabaseWithoutInternals[PublicCompositeTypeNameOrOptions["schema"]]["CompositeTypes"][CompositeTypeName]
  : PublicCompositeTypeNameOrOptions extends keyof DefaultSchema["CompositeTypes"]
    ? DefaultSchema["CompositeTypes"][PublicCompositeTypeNameOrOptions]
    : never

export const Constants = {
  public: {
    Enums: {
      user_role: ["admin", "user"],
    },
  },
} as const
