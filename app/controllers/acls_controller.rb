# frozen_string_literal: true

class AclsController < ApplicationController
  include PaginationMethods

  layout :site_layout

  before_action :authorize_web
  before_action :set_locale

  authorize_resource

  before_action :check_database_readable
  before_action :check_database_writable, :except => [:index]
  before_action :set_acl, :only => [:edit, :update, :destroy]

  def index
    @params = params.permit(:address, :domain, :mx, :k, :v, :before, :after)

    acls = Acl.all
    acls = acls.where("address <<= ? OR address >>= ?", @params[:address], @params[:address]) if @params[:address].present?
    acls = acls.where(:domain => @params[:domain]) if @params[:domain].present?
    acls = acls.where(:mx => @params[:mx]) if @params[:mx].present?
    acls = acls.where(:k => @params[:k]) if @params[:k].present?
    acls = acls.where(:v => @params[:v]) if @params[:v].present?

    @acls_count = acls.limit(501).count
    @acls_count = I18n.t("count.at_least_pattern", :count => 500) if @acls_count > 500

    @acls = get_page_items(acls)
  end

  def new
    @acl = Acl.new
  end

  def edit; end

  def create
    @acl = Acl.new(acl_params)

    if @acl.save
      redirect_to acls_path, :notice => t(".success")
    else
      render :new, :status => :unprocessable_content
    end
  end

  def update
    if @acl.update(acl_params)
      redirect_to acls_path, :notice => t(".success"), :status => :see_other
    else
      render :edit, :status => :unprocessable_content
    end
  end

  def destroy
    @acl.destroy
    redirect_to acls_path, :notice => t(".success"), :status => :see_other
  end

  private

  def set_acl
    @acl = Acl.find(params.expect(:id))
  end

  def acl_params
    params.expect(:acl => [:address, :domain, :mx, :k, :v])
  end
end
